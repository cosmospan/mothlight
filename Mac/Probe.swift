import Combine
import AppKit
@preconcurrency import WebKit
import Network

// Invoked only by explicit command-line diagnostics. Never print the exit IP.
@MainActor final class Probe: NSObject, WKNavigationDelegate {
    private let circuit = Circuit()
    private let page = Page()
    private var testView: WKWebView?
    private var timer: Timer?
    private var monitor: AnyCancellable?

    func run(_ mode: String) {
        let live = mode == "--check-tor"
        timer = Timer.scheduledTimer(withTimeInterval: live ? 190 : 15, repeats: false) { _ in
            Task { @MainActor in self.finish(false, "Timed out") }
        }
        if live {
            page.circuit = circuit
            monitor = circuit.$phase.sink { [weak self] phase in
                if phase == .failed {
                    DispatchQueue.main.async { self?.finish(false, "Tor startup failed") }
                }
            }
            circuit.onReady = { [weak self] in
                print("Bundled Tor bootstrapped. Checking WebKit.")
                self?.page.go("https://check.torproject.org/api/ip")
            }
            page.completion = { [weak self] ok in
                guard let self, ok, let web = self.page.web else {
                    self?.finish(false, "WebKit navigation failed")
                    return
                }
                web.evaluateJavaScript("document.body.innerText") { result, _ in
                    guard let text = result as? String,
                          let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
                          json["IsTor"] as? Bool == true else {
                        self.finish(false, "Could not confirm a Tor exit")
                    }
                    self.finish(true, "WebKit received IsTor=true from check.torproject.org")
                }
            }
            circuit.start()
        } else if let port = UInt16(mode), port > 1023, let endpoint = NWEndpoint.Port(rawValue: port) {
            let view = Page.makeView(Circuit.proxiedStore(endpoint))
            testView = view
            view.navigationDelegate = self
            view.load(URLRequest(url: URL(string: "https://mothlight-probe.invalid/")!))
        } else { finish(false, "Invalid diagnostic mode") }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(true, "WebKit refused navigation after proxy rejection")
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finish(false, "Unexpected navigation success")
    }
    private func finish(_ ok: Bool, _ message: String) -> Never {
        print((ok ? "PASS " : "FAIL ") + message)
        page.clear()
        circuit.end()
        exit(ok ? 0 : 1)
    }
}
