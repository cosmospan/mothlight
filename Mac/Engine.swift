import AppKit
import Network
@preconcurrency import WebKit

// Keep all Blood calls on the main thread. A denied or trapped operation
// returns zero and can never be mistaken for a usable URL or Tor port.
@MainActor enum Engine {
    static func destination(_ text: String, submitted: Bool) -> URL? {
        guard text.utf8.count <= 8192 else { return nil }
        let input = Array(text.utf8)
        var output = [UInt8](repeating: 0, count: 32768)
        let n = ml_address(input, input.count, submitted ? 1 : 0, &output, output.count)
        guard n > 0, n <= output.count, blood_last_trap_code() == 0,
              let url = URL(string: String(decoding: output.prefix(Int(n)), as: UTF8.self)),
              url.host != nil, url.user == nil, url.password == nil, url.port == nil else { return nil }
        return url
    }

    static func options() -> [String]? {
        var buffer = [UInt8](repeating: 0, count: 2048)
        let n = ml_tor_options(&buffer, buffer.count)
        guard n > 0, n <= buffer.count, blood_last_trap_code() == 0 else { return nil }
        return String(decoding: buffer.prefix(Int(n)), as: UTF8.self).components(separatedBy: "\n")
    }
}

@MainActor final class Circuit: ObservableObject {
    enum Phase: Equatable { case offline, starting, online, failed }
    @Published private(set) var phase: Phase = .offline
    @Published private(set) var percent: UInt32 = 0
    @Published private(set) var message = ""
    private var port: UInt32 = 0
    private var child: Process?
    private var pipe: Pipe?
    private var partial = Data()
    private var timer: Timer?
    var onEnd: (() -> Void)?
    var onReady: (() -> Void)?
    private(set) var store: WKWebsiteDataStore?
    var canBrowse: Bool { phase == .online && child?.isRunning == true && store != nil }

    func start() {
        guard phase != .online && phase != .starting else { return }
        message = ""
        phase = .starting
        guard let resources = Bundle.main.resourceURL, let flags = Engine.options() else {
            end("Missing browser components. Rebuild Mothlight.")
            return
        }
        do {
            let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
                .appendingPathComponent("Mothlight/Tor", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                     attributes: [.posixPermissions: 0o700])
            let p = Process(), output = Pipe()
            p.executableURL = resources.appendingPathComponent("tor/tor")
            p.environment = ["PATH": "/usr/bin:/bin", "LANG": "C", "HOME": dir.path]
            p.currentDirectoryURL = dir
            p.arguments = ["-f", resources.appendingPathComponent("mothlight.conf").path,
                           "--DataDirectory", dir.path, "--__OwningControllerProcess", String(getpid()),
                           "--GeoIPFile", resources.appendingPathComponent("data/geoip").path,
                           "--GeoIPv6File", resources.appendingPathComponent("data/geoip6").path] + flags
            p.standardInput = FileHandle.nullDevice
            p.standardOutput = output
            p.standardError = output
            child = p
            pipe = output
            output.fileHandleForReading.readabilityHandler = { [weak self, weak p] handle in
                let bytes = handle.availableData
                if bytes.isEmpty { handle.readabilityHandler = nil; return }
                DispatchQueue.main.async {
                    guard let self, let p, self.child === p else { return }
                    self.consume(bytes)
                }
            }
            p.terminationHandler = { [weak self] task in
                DispatchQueue.main.async {
                    guard let self, self.child === task else { return }
                    self.end("Tor stopped. Check your connection and try again.")
                }
            }
            try p.run()
            timer = Timer.scheduledTimer(withTimeInterval: 150, repeats: false) { [weak self] _ in
                Task { @MainActor in
                    if self?.phase == .starting { self?.end("Tor took too long to connect. Please retry.") }
                }
            }
        } catch { end("Could not start bundled Tor. Check app permissions.") }
    }

    private func consume(_ bytes: Data) {
        partial.append(bytes)
        while let i = partial.firstIndex(of: 10) {
            let line = Array(partial[..<i])
            partial.removeSubrange(...i)
            guard phase == .starting else { continue }
            let event = ml_tor_line(line, line.count)
            if event > 1024 { port = event - 1024 }
            if (1...101).contains(event) { percent = event - 1 }
            if ml_ready(percent, port, child?.isRunning == true ? 1 : 0) == 1,
               let listener = NWEndpoint.Port(rawValue: UInt16(port)) {
                timer?.invalidate()
                store = Self.proxiedStore(listener)
                phase = .online
                onReady?()
            }
        }
        if partial.count > 65536 { end("Unexpected Tor output. Please restart.") }
    }

    static func proxiedStore(_ port: NWEndpoint.Port) -> WKWebsiteDataStore {
        let store = WKWebsiteDataStore.nonPersistent()
        var proxy = ProxyConfiguration(socksv5Proxy: .hostPort(host: "127.0.0.1", port: port))
        proxy.allowFailover = false
        store.proxyConfigurations = [proxy]
        return store
    }

    func end(_ problem: String = "") {
        timer?.invalidate()
        timer = nil
        phase = problem.isEmpty ? .offline : .failed
        onEnd?()
        store = nil
        let p = child
        child = nil
        pipe?.fileHandleForReading.readabilityHandler = nil
        if p?.isRunning == true { p?.terminate() }
        pipe = nil
        partial.removeAll()
        port = 0
        percent = 0
        message = problem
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
    weak var circuit: Circuit?
    var completion: ((Bool) -> Void)?
    private var updates: [NSKeyValueObservation] = []

    func go(_ text: String) {
        guard let circuit, circuit.canBrowse, let store = circuit.store else { return }
        guard let url = Engine.destination(text, submitted: true) else {
            error = "Enter an HTTPS address or a valid v3 onion address."
            return
        }
        if web == nil {
            let view = Self.makeView(store)
            view.navigationDelegate = self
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
        web?.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60))
    }

    static func makeView(_ store: WKWebsiteDataStore) -> WKWebView {
        let conf = WKWebViewConfiguration()
        conf.websiteDataStore = store
        conf.defaultWebpagePreferences.allowsContentJavaScript = false
        conf.preferences.javaScriptCanOpenWindowsAutomatically = false
        conf.mediaTypesRequiringUserActionForPlayback = .all
        let view = WKWebView(frame: .zero, configuration: conf)
        view.allowsBackForwardNavigationGestures = true
        view.allowsLinkPreview = false
        return view
    }

    func clear() {
        updates.removeAll()
        web?.navigationDelegate = nil
        web?.uiDelegate = nil
        web?.stopLoading()
        web = nil
        address = ""
        title = "New tab"
        error = ""
        back = false
        forward = false
        loading = false
        progress = 0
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
        guard circuit?.canBrowse == true, let url = action.request.url,
              Engine.destination(url.absoluteString, submitted: false) != nil,
              !action.shouldPerformDownload else {
            decisionHandler(.cancel)
            if action.targetFrame?.isMainFrame != false {
                error = "Navigation blocked by the address policy."
                loading = false
            }
            return
        }
        if action.targetFrame == nil {
            decisionHandler(.cancel)
            if action.request.httpMethod == "GET" { go(url.absoluteString) }
        } else { decisionHandler(.allow) }
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let allowed = circuit?.canBrowse == true && response.canShowMIMEType &&
            Engine.destination(response.response.url?.absoluteString ?? "", submitted: false) != nil
        if !allowed && response.isForMainFrame { error = "Unsupported page or download."; loading = false }
        decisionHandler(allowed ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        loading = true
        error = ""
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refresh()
        loading = false
        completion?(true)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError problem: Error) {
        if (problem as NSError).code == NSURLErrorCancelled { loading = false; return }
        loading = false
        error = "Page unavailable. Check the address or try again over Tor."
        completion?(false)
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError problem: Error) {
        self.webView(webView, didFailProvisionalNavigation: navigation, withError: problem)
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loading = false
        error = "The web process stopped. Reload the page to retry."
    }
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) { decisionHandler(.deny) }
}
