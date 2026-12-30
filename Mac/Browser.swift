import SwiftUI
@preconcurrency import WebKit

@MainActor final class Browser: ObservableObject {
    let circuit = Circuit()
    @Published var pages = [Page()]
    @Published var index = 0
    @Published var focus = UUID()
    @Published var info = false
    @Published var confirm = false
    var current: Page { pages[index] }

    init() {
        current.circuit = circuit
        circuit.onEnd = { [weak self] in
            guard let self else { return }
            pages.forEach { $0.clear() }
            index = 0
            pages = [Page()]
            current.circuit = circuit
        }
    }

    func add() {
        guard pages.count < 12 else { return }
        let tab = Page()
        tab.circuit = circuit
        pages.append(tab)
        index = pages.count - 1
    }
    func close(_ n: Int) {
        guard pages.indices.contains(n) else { return }
        pages[n].clear()
        if pages.count == 1 { return }
        if n < index || index == pages.count - 1 { index -= 1 }
        pages.remove(at: n)
    }
}

struct WebSurface: NSViewRepresentable {
    let view: WKWebView
    func makeNSView(context: Context) -> WKWebView { view }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

struct Tool: View {
    var symbol: String
    var hint: String
    var enabled = true
    var perform: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: perform) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                .frame(width: 29, height: 29)
                .background(.white.opacity(over && enabled ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(hint).accessibilityLabel(hint)
            .opacity(enabled ? 1 : 0.33).disabled(!enabled).onHover { over = $0 }
    }
}

struct Tab: View {
    @ObservedObject var page: Page
    var active: Bool
    var select: () -> Void
    var close: () -> Void
    var body: some View {
        HStack(spacing: 7) {
            HStack(spacing: 7) {
                if page.web == nil { Moth().frame(width: 23, height: 19) }
                else { Image(systemName: "globe").foregroundStyle(Color.mist) }
                Text(page.title).lineLimit(1).font(.system(size: 12, weight: .medium))
                Spacer(minLength: 0)
            }.contentShape(Rectangle()).onTapGesture(perform: select)
            Button(action: close) { Image(systemName: "xmark").font(.system(size: 10)).frame(width: 16,height: 20) }
                .buttonStyle(.plain).accessibilityLabel("Close tab")
        }.padding(.horizontal, 10).frame(width: 180,height: 32)
            .background(active ? Color(hex:0x222F34) : Color.white.opacity(0.035),
                        in: UnevenRoundedRectangle(topLeadingRadius: 9, topTrailingRadius: 9))
    }
}

struct BrowserView: View {
    @ObservedObject var browser: Browser
    @ObservedObject var circuit: Circuit
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Color.clear.frame(width: 79)
                ScrollViewReader { reader in
                    ScrollView(.horizontal) {
                        HStack(spacing: 4) {
                            ForEach(Array(browser.pages.enumerated()), id: \.element.id) { n, tab in
                                Tab(page: tab, active: browser.index == n,
                                    select: { browser.index = n }, close: { browser.close(n) }).id(tab.id)
                            }
                            Tool(symbol:"plus", hint:"New tab  ⌘T", enabled:browser.pages.count < 12) { browser.add() }
                        }
                    }.scrollIndicators(.hidden)
                        .onChange(of: browser.index) { reader.scrollTo(browser.current.id) }
                }
                Text("MOTHLIGHT").font(.system(size: 10, weight: .semibold)).tracking(2.2)
                    .foregroundStyle(Color.mist.opacity(0.8)).padding(.horizontal, 18)
            }.frame(height: 32).padding(.top, 8).background(Color(hex:0x0E171C))
            Content(browser: browser, circuit: circuit, page: browser.current).id(browser.current.id)
        }.preferredColorScheme(.dark).background(Color.night)
            .sheet(isPresented: $browser.info) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack { Moth().frame(width: 49,height: 38); Text("About this session").font(.title2.bold()) }
                    Text("Mothlight is an experimental WebKit browser. It lacks Tor Browser’s fingerprinting defenses and site isolation. Use official Tor Browser for sensitive browsing.")
                    Text("The app runs its own Tor process. Tabs share a temporary website data store until you disconnect. Tor keeps relay and guard state on this Mac.")
                    Text("JavaScript and downloads are disabled. Search terms go to DuckDuckGo through Tor. A Tor exit check confirms only that request.")
                    HStack {
                        if circuit.canBrowse {
                            Button("Check Tor") {
                                browser.info = false
                                browser.current.go("https://check.torproject.org/")
                            }
                        }
                        Spacer()
                        Button("Done") { browser.info = false }.keyboardShortcut(.defaultAction)
                    }
                }.foregroundStyle(.white).lineSpacing(4).padding(28).frame(width: 440)
            }
            .alert("Disconnect and close all tabs?", isPresented: $browser.confirm) {
                Button("Cancel", role: .cancel) {}
                Button("Disconnect", role: .destructive) { circuit.end() }
            } message: { Text("Your temporary website data will be discarded.") }
    }
}

struct Content: View {
    @ObservedObject var browser: Browser
    @ObservedObject var circuit: Circuit
    @ObservedObject var page: Page
    @FocusState private var focused: Bool
    @State private var draft = ""
    var online: Bool { circuit.phase == .online }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Tool(symbol: "arrow.left", hint: "Back", enabled: page.back) { page.web?.goBack() }
                Tool(symbol: "arrow.right", hint: "Forward", enabled: page.forward) { page.web?.goForward() }
                Tool(symbol: page.loading ? "xmark" : "arrow.clockwise", hint: page.loading ? "Stop" : "Reload",
                     enabled: page.web != nil) {
                    if page.loading { page.web?.stopLoading(); page.loading = false } else { page.web?.reload() }
                }
                Tool(symbol: "house", hint: "Home", enabled: page.web != nil) { page.clear(); draft = "" }
                HStack(spacing: 9) {
                    Image(systemName: page.web == nil ? "magnifyingglass" : "globe").foregroundStyle(Color.mist)
                    TextField(online ? "Search DuckDuckGo or enter an address" : "Connect to Tor to browse", text: $draft)
                        .disabled(!online).textFieldStyle(.plain).focused($focused).autocorrectionDisabled()
                        .onSubmit { focused = false; page.go(draft); draft = page.address }
                        .onExitCommand { draft = page.address; focused = false }
                    if online && !draft.isEmpty {
                        Tool(symbol:"arrow.right.circle.fill", hint:"Go") { page.go(draft); focused = false; draft = page.address }
                    }
                }.padding(.horizontal, 13).frame(height: 33)
                    .background(Color(hex:0x111C21),in: Capsule())
                    .overlay(Capsule().stroke(focused ? Color.pollen : .white.opacity(0.08)))
                    .padding(.horizontal, 10)
                Button {
                    if online { browser.confirm = true }
                    else if circuit.phase == .starting { circuit.end() } else { circuit.start() }
                } label: {
                    HStack(spacing: 7) {
                        Circle().fill(online ? Color(hex:0x86E6C0) : circuit.phase == .starting ? Color.pollen : Color.mist)
                            .frame(width: 7, height: 7)
                        Text(online ? "Tor connected" : circuit.phase == .starting ? "Connecting" : "Offline")
                            .font(.system(size: 12, weight: .medium))
                    }.padding(.horizontal, 10).frame(height: 30).background(.white.opacity(0.05),in: Capsule())
                }.buttonStyle(.plain).help(online ? "Disconnect Tor" : circuit.phase == .starting ? "Cancel" : "Connect to Tor")
                Tool(symbol:"info.circle", hint:"Session information") { browser.info = true }
            }.padding(.horizontal, 12).frame(height: 52).background(Color(hex:0x222F34))
            if !page.error.isEmpty {
                HStack {
                    Image(systemName: "exclamationmark.triangle")
                    Text(page.error)
                    Spacer()
                    Tool(symbol: "xmark", hint: "Dismiss") { page.error = "" }
                }.padding(.horizontal, 16).padding(.vertical, 4).background(Color.pollen.opacity(0.13))
            }
            ZStack(alignment: .top) {
                if let web = page.web {
                    WebSurface(view: web).id(ObjectIdentifier(web))
                } else {
                    Home(circuit: circuit, page: page, info: { browser.info = true })
                }
                if page.loading {
                    GeometryReader { frame in
                        Color.pollen.frame(width: frame.size.width * max(0.04,page.progress),height: 2)
                    }.allowsHitTesting(false)
                }
            }.frame(maxWidth: .infinity,maxHeight: .infinity)
        }.onAppear { draft = page.address }
            .onChange(of: page.address) { if !focused { draft = page.address } }
            .onChange(of: focused) { if !focused { draft = page.address } }
            .onChange(of: browser.focus) {
                focused = true
                DispatchQueue.main.async { (NSApp.keyWindow?.firstResponder as? NSTextView)?.selectAll(nil) }
            }
    }
}

struct Home: View {
    @ObservedObject var circuit: Circuit
    @ObservedObject var page: Page
    var info: () -> Void
    @State private var query = ""
    @State private var hover = false

    var body: some View {
        ZStack {
            Dusk()
            VStack(spacing: 0) {
                Spacer()
                ZStack {
                    Circle().fill(.radialGradient(colors: [Color.pollen.opacity(0.2),.clear],center:.center,startRadius:0,endRadius:85))
                    Circle().stroke(Color.pollen.opacity(0.48),lineWidth: 1).frame(width: 100)
                    Circle().stroke(Color.pollen.opacity(0.16),lineWidth: 1).frame(width: 118)
                    Moth().frame(width: 140, height: 104)
                    Image(systemName: "sparkle").font(.system(size:15)).foregroundStyle(Color.pollen).offset(y:-57)
                }.frame(width: 170,height: 142)
                Text("Mothlight").font(.system(size: 58, weight: .medium, design: .serif))
                    .tracking(-1.8).foregroundStyle(Color(hex: 0xFFF5E3))
                if circuit.phase == .online {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.mist)
                        TextField("Search DuckDuckGo or enter an address", text: $query)
                            .font(.system(size: 15)).textFieldStyle(.plain).autocorrectionDisabled()
                            .onSubmit { page.go(query) }
                        Tool(symbol:"arrow.right",hint:"Go") { page.go(query) }
                    }.padding(.horizontal, 18).frame(width: 480, height: 50)
                        .background(.black.opacity(0.35),in: Capsule()).overlay(Capsule().stroke(.white.opacity(0.22)))
                        .padding(.top, 24)
                    HStack(spacing: 12) {
                        shortcut("checkmark.shield","Check Tor","https://check.torproject.org/")
                        shortcut("globe","Tor Project","https://www.torproject.org/")
                        shortcut("book","Wikipedia","https://en.wikipedia.org/")
                    }.padding(.top, 18)
                } else if circuit.phase == .starting {
                    Text("Connecting to Tor  ·  \(circuit.percent)%").font(.system(size: 16)).padding(.top, 14)
                    ProgressView(value: Double(circuit.percent),total: 100).tint(Color.pollen).frame(width: 260).padding(.top, 22)
                    Button("Cancel") { circuit.end() }.buttonStyle(.plain).padding(.top, 16)
                } else {
                    Text(circuit.message.isEmpty ? "A temporary browsing session over Tor" : circuit.message)
                        .font(.system(size: 16)).foregroundStyle(Color(hex:0xD2DFDB)).padding(.top, 11)
                    Button { circuit.start() } label: {
                        HStack(spacing: 16) {
                            Text(circuit.phase == .failed ? "Try again" : "Connect to Tor")
                            Image(systemName: "arrow.right")
                        }.font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.night)
                            .frame(width: 206,height: 48).background(hover ? Color(hex:0xFFE0AA) : Color.pollen,in: Capsule())
                    }.buttonStyle(.plain).padding(.top, 30).onHover { hover = $0 }
                }
                Spacer()
                Spacer().frame(height: 54)
            }
            VStack {
                Spacer()
                Button(action: info) {
                    HStack(spacing: 7) {
                        Image(systemName: "info.circle")
                        Text("Experimental browser  ·  For anonymity, use Tor Browser")
                    }.font(.system(size: 12,weight: .medium)).foregroundStyle(Color(hex:0xD6DFDB))
                        .padding(.vertical, 8).padding(.horizontal, 13).background(Color.night.opacity(0.72),in: Capsule())
                }.buttonStyle(.plain).padding(.bottom, 19)
            }
        }
    }

    func shortcut(_ icon: String, _ title: String, _ address: String) -> some View {
        Button { page.go(address) } label: {
            HStack { Image(systemName: icon).foregroundStyle(Color.pollen); Text(title) }
                .padding(.horizontal, 14).frame(height: 36).background(Color.night.opacity(0.64), in: Capsule())
        }.buttonStyle(.plain)
    }
}
