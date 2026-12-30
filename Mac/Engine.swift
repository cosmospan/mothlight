import AppKit

@preconcurrency import WebKit

// Blood returns a zero length for denied or trapped address conversions.
@MainActor enum Engine {
    static func destination(_ text: String, submitted: Bool) -> URL? {
        guard text.utf8.count <= 8192 else { return nil }
        let input = Array(text.utf8)
        var output = [UInt8](repeating: 0, count: 32768)
        let n = ml_address(input, input.count, submitted ? 1 : 0, &output, output.count)
        guard n > 0, n <= output.count, blood_last_trap_code() == 0,
              let url = URL(string: String(decoding: output.prefix(Int(n)), as: UTF8.self)),
              url.host != nil, url.user == nil, url.password == nil else { return nil }
        return url
    }

}

@MainActor final class DNS: ObservableObject {
    @Published var enabled = true
    @Published var last = "No hints yet"
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.maxConcurrentOperationCount = 2
        q.qualityOfService = .utility
        return q
    }()
    private var recent: [String: Date] = [:]
    private var pending: Task<Void, Never>?
    func hover(_ url: String, inside: Bool) {
        pending?.cancel()
        guard enabled, inside, let host = URL(string: url)?.host else { return }
        pending = Task {
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, enabled else { return }
            recent = recent.filter { Date().timeIntervalSince($0.value) < 60 }
            guard recent[host] == nil, queue.operationCount < 4 else { return }
            recent[host] = Date()
            queue.addOperation { [weak self] in
                let t = ProcessInfo.processInfo.systemUptime
                let success = DNS.resolve(host)
                let ms = (ProcessInfo.processInfo.systemUptime - t) * 1000
                DispatchQueue.main.async {
                    self?.last = success ? String(format: "%.1f ms", ms) : "Unavailable"
                }
            }
        }
    }
    nonisolated static func resolve(_ host: String) -> Bool {
        let b = Array(host.utf8)
        return ml_resolve(b,b.count) > 0
    }
}

@MainActor final class Page: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate {
    let id = UUID()
    @Published var web: WKWebView?
    @Published var address = ""
    @Published var title = "New tab"
    @Published var error = ""
    @Published var back = false
    @Published var forward = false
    @Published var loading = false
    @Published var progress: Double = 0
    weak var browser: Browser?
    @Published var sleeping = false
    @Published var pinned = false
    @Published var lastLoad: Int?
    private static var generation: UInt64 = 0
    private(set) var documentID = ""
    var visited: UInt64 = 0
    var protected = false
    private var post = false
    private var history: Any?
    private var began = 0.0
    var eligible: Bool {
        !pinned && !loading && !protected && !post && web?.isLoading == false &&
            !address.isEmpty && error.isEmpty && web?.url?.scheme != nil
    }
    private var updates: [NSKeyValueObservation] = []

    func go(_ text: String) {
        guard let store = browser?.store else { return }
        guard let url = Engine.destination(text, submitted: true) else {
            error = "Use HTTPS, a local development address, or a search term."
            return
        }
        if web == nil {
            let view = Self.makeView(store)
            view.navigationDelegate = self
            if let state = history { view.interactionState = state; history = nil }
            sleeping = false
            view.uiDelegate = self
            web = view
            updates = [view.observe(\.estimatedProgress) { [weak self] _,_ in
                DispatchQueue.main.async { self?.progress = self?.web?.estimatedProgress ?? 0 }
            }, view.observe(\.url) { [weak self] _,_ in
                DispatchQueue.main.async { self?.refresh() }
            }]
        }
        error = ""
        address = url.absoluteString
        title = url.host ?? "Loading"
        loading = true
        if web?.url == url, web?.backForwardList.currentItem != nil {
            web?.reload()
        } else {
            web?.load(URLRequest(url: url, timeoutInterval: 45))
        }
        browser?.scheduleTrim()
    }

    static func makeView(_ store: WKWebsiteDataStore) -> WKWebView {
        let conf = WKWebViewConfiguration()
        conf.websiteDataStore = store
        conf.defaultWebpagePreferences.allowsContentJavaScript = true
        conf.preferences.javaScriptCanOpenWindowsAutomatically = false
        conf.mediaTypesRequiringUserActionForPlayback = .all
        let view = WKWebView(frame: CGRect(x: 0,y: 0,width: 1280,height: 800), configuration: conf)
        view.allowsBackForwardNavigationGestures = true
        view.allowsLinkPreview = false
        return view
    }

    func releaseView() {
        updates.removeAll()
        web?.navigationDelegate = nil
        web?.uiDelegate = nil
        web?.stopLoading()
        web = nil
    }

    func sleep() {
        guard eligible else { return }
        history = web?.interactionState
        releaseView()
        sleeping = true
    }

    func clear() {
        sleeping = false
        protected = false
        pinned = false
        post = false
        history = nil
        lastLoad = nil
        releaseView()
        address = ""
        title = "New tab"
        error = ""
        back = false
        forward = false
        loading = false
        progress = 0
        browser?.scheduleTrim()
    }

    func refresh() {
        guard let web else { return }
        if let url = web.url {
            address = url.absoluteString
            title = web.title?.isEmpty == false ? web.title! : (url.host ?? "Page")
        }
        back = web.canGoBack
        forward = web.canGoForward
        loading = web.isLoading
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.targetFrame?.isMainFrame == false {
            decisionHandler(action.shouldPerformDownload ? .cancel : .allow)
            return
        }
        guard let url = action.request.url,
              Engine.destination(url.absoluteString, submitted: false) != nil,
              !action.shouldPerformDownload else {
            decisionHandler(.cancel)
            if action.targetFrame?.isMainFrame != false {
                error = "Navigation blocked by the address policy."
                loading = false
            }
            return
        }
        if action.targetFrame?.isMainFrame == true { post = action.request.httpMethod != "GET" }
        if action.targetFrame == nil {
            decisionHandler(.cancel)
            if action.request.httpMethod == "GET" { browser?.add(url.absoluteString) }
        } else { decisionHandler(.allow) }
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if !response.isForMainFrame { decisionHandler(.allow); return }
        let allowed = response.canShowMIMEType &&
            Engine.destination(response.response.url?.absoluteString ?? "", submitted: false) != nil
        if !allowed && response.isForMainFrame { error = "Unsupported page or download."; loading = false }
        decisionHandler(allowed ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        began = ProcessInfo.processInfo.systemUptime
        loading = true
        error = ""
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refresh()
        loading = false
        if began > 0 { lastLoad = Int((ProcessInfo.processInfo.systemUptime - began)*1000) }
        browser?.scheduleTrim()
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError problem: Error) {
        if (problem as NSError).code == NSURLErrorCancelled { loading = false; return }
        loading = false
        error = "Page unavailable. Check the address or your connection."
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError problem: Error) {
        self.webView(webView, didFailProvisionalNavigation: navigation, withError: problem)
    }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        Self.generation += 1
        documentID = String(Self.generation, radix:36)
        protected = false
        refresh()
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loading = false
        error = "The web process stopped. Reload the page to retry."
    }
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) { decisionHandler(.deny) }
}
