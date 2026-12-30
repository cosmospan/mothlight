import SwiftUI
@preconcurrency import WebKit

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
                if page.pinned { Image(systemName:"pin.fill").foregroundStyle(Color.pollen) }
                else if page.sleeping { Image(systemName:"moon.zzz").foregroundStyle(Color.mist) }
                else if page.web == nil { Moth().frame(width: 23, height: 19) }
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
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Color.clear.frame(width: 79)
                ScrollViewReader { reader in
                    ScrollView(.horizontal) {
                        HStack(spacing: 4) {
                            ForEach(Array(browser.pages.enumerated()), id: \.element.id) { n, tab in
                                Tab(page: tab, active: browser.index == n,
                                    select: { browser.select(n) }, close: { browser.close(n) }).id(tab.id)
                            }
                            Tool(symbol:"plus", hint:"New tab  ⌘T", enabled:browser.pages.count < 64) { browser.add() }
                        }
                    }.scrollIndicators(.hidden)
                        .onChange(of: browser.index) { reader.scrollTo(browser.current.id) }
                }
                Text("MOTHLIGHT  /  DIRECT").font(.system(size: 10, weight: .semibold)).tracking(2.2)
                    .foregroundStyle(Color.mist.opacity(0.8)).padding(.horizontal, 18)
            }.frame(height: 32).padding(.top, 8).background(Color(hex:0x0E171C))
            Content(browser: browser, page: browser.current).id(browser.current.id)
        }.preferredColorScheme(.dark).background(Color.night)
            .sheet(isPresented: $browser.info) { Dashboard(browser:browser,dns:browser.dns) }
            .sheet(isPresented: $browser.showingTabs) { Switcher(browser:browser) }
    }
}

struct Switcher: View {
    @ObservedObject var browser: Browser
    @State private var search = ""
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            TextField("Find a tab or bookmark",text:$search).textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:10) {
                    ForEach(Array(browser.pages.enumerated()),id:\.element.id) { n,tab in
                        if search.isEmpty || (tab.title+tab.address).localizedCaseInsensitiveContains(search) {
                            Button { browser.showingTabs = false; browser.select(n) } label: {
                                Label(tab.title,systemImage:tab.sleeping ? "moon.zzz" : "macwindow").lineLimit(1)
                            }.buttonStyle(.plain)
                        }
                    }
                    Divider()
                    ForEach(browser.favorites,id:\.self) { site in
                        if search.isEmpty || site.localizedCaseInsensitiveContains(search) {
                            Button { browser.showingTabs = false; browser.add(site) } label: {
                                Label(site,systemImage:"star").lineLimit(1)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            Button("Done") { browser.showingTabs = false }.keyboardShortcut(.cancelAction)
        }.padding(24).frame(width:490,height:370)
    }
}

struct Dashboard: View {
    @ObservedObject var browser: Browser
    @ObservedObject var dns: DNS
    @State private var copied = false
    var body: some View {
        VStack(alignment:.leading, spacing:18) {
            HStack { Moth().frame(width:48,height:34); Text("Performance").font(.title2.bold()); Spacer()
                Button("Done") { browser.info = false }.keyboardShortcut(.defaultAction) }
            HStack(spacing:30) {
                stat("Live tabs",String(browser.live))
                stat("Sleeping",String(browser.sleeping))
                stat("Live target",String(browser.budget))
                stat("Last DNS hint",dns.last)
            }
            if let ms = browser.current.lastLoad {
                Text("Current tab · last navigation \(ms) ms").foregroundStyle(Color.mist)
            }
            Divider()
            Toggle("Memory saver",isOn:$browser.saver)
            Text("Keep up to two live tabs when possible. Idle pages reload on return. Pin tabs to keep important work awake.").foregroundStyle(Color.mist)
            Toggle("Warm DNS for shortcuts",isOn:$dns.enabled)
            Text("Hovering over a shortcut can send its hostname to the Mac’s resolver before you click. Search keystrokes stay local.").foregroundStyle(Color.mist)
            Divider()
            Text("Direct connection  ·  WebKit  ·  Temporary session").font(.callout.bold())
            Text("Websites see your normal connection. Bookmarks are saved on this Mac. Agent sessions run in a separate process.").foregroundStyle(Color.mist)
            Button(copied ? "Copied MCP configuration" : "Copy MCP configuration") {
                guard let path = Bundle.main.executableURL?.path else { return }
                let config = ["mcpServers":["mothlight":["command":path,"args":["--mcp"]] as [String:Any]]]
                if let data = try? JSONSerialization.data(withJSONObject:config,options:[.prettyPrinted,.withoutEscapingSlashes]) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(String(decoding:data,as:UTF8.self),forType:.string)
                    copied = true
                }
            }
        }.padding(26).frame(width:480).lineSpacing(3)
    }
    func stat(_ name:String,_ value:String) -> some View {
        VStack(alignment:.leading) { Text(value).font(.title3.monospacedDigit()).foregroundStyle(Color.pollen); Text(name).font(.caption) }
    }
}

struct Content: View {
    @ObservedObject var browser: Browser
    @ObservedObject var page: Page
    @FocusState private var focused: Bool
    @State private var draft = ""
    @State private var findText = ""
    @FocusState private var finding: Bool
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
                    TextField("Search DuckDuckGo or enter an address", text: $draft)
                        .textFieldStyle(.plain).focused($focused).autocorrectionDisabled()
                        .onSubmit { focused = false; page.go(draft); draft = page.address }
                        .onExitCommand { draft = page.address; focused = false }
                    if !draft.isEmpty {
                        Tool(symbol:"arrow.right.circle.fill", hint:"Go") { page.go(draft); focused = false; draft = page.address }
                    }
                }.padding(.horizontal, 13).frame(height: 33)
                    .background(Color(hex:0x111C21),in: Capsule())
                    .overlay(Capsule().stroke(focused ? Color.pollen : .white.opacity(0.08)))
                    .padding(.horizontal, 10)
                Tool(symbol:browser.favorites.contains(page.address) ? "star.fill" : "star",hint:"Bookmark  ⌘D",enabled:page.web != nil) { browser.bookmark() }
                Tool(symbol:page.pinned ? "pin.fill" : "pin",hint:"Keep tab awake",enabled:page.web != nil) { page.pinned.toggle(); browser.scheduleTrim() }
                Tool(symbol:"square.on.square",hint:"Tabs and bookmarks  ⌘K") { browser.showingTabs = true }
                Tool(symbol:"speedometer",hint:"Performance") { browser.info = true }
            }.padding(.horizontal, 12).frame(height: 52).background(Color(hex:0x222F34))
            if browser.find {
                HStack {
                    Spacer()
                    TextField("Find on page",text:$findText).frame(width:240).focused($finding).onAppear { finding = true }.onExitCommand { browser.find = false }.onSubmit { search(false) }
                    Tool(symbol:"chevron.up",hint:"Previous") { search(true) }
                    Tool(symbol:"chevron.down",hint:"Next") { search(false) }
                    Tool(symbol:"xmark",hint:"Close find") { browser.find = false }
                }.padding(.horizontal,16)
            }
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
                    Home(browser: browser, page: page)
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
    func search(_ backwards:Bool) {
        let options = WKFindConfiguration()
        options.backwards = backwards
        options.wraps = true
        page.web?.find(findText,configuration:options,completionHandler:{ _ in })
    }
}

struct Home: View {
    @ObservedObject var browser: Browser
    @ObservedObject var page: Page

    @State private var query = ""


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
                Group {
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
                        shortcut("chevron.left.forwardslash.chevron.right","GitHub","https://github.com/")
                        shortcut("book","Wikipedia","https://en.wikipedia.org/")
                        shortcut("play.rectangle","YouTube","https://www.youtube.com/")
                        if let first = browser.favorites.first { shortcut("star.fill",URL(string:first)?.host ?? "Saved",first) }
                    }.padding(.top, 18)
                }
                Spacer()
                Spacer().frame(height: 54)
            }
            VStack {
                Spacer()
                HStack {
                    Button { browser.info = true } label: {
                        Label("\(browser.live) live   ·   \(browser.sleeping) sleeping",systemImage:"speedometer")
                    }
                    Spacer()
                    Button { browser.showingTabs = true } label: {
                        Text("Tabs & bookmarks    ⌘K")
                    }
                }.font(.system(size:12, weight:.medium)).buttonStyle(.plain)
                    .foregroundStyle(Color.mist).padding(22)
            }
        }
    }

    func shortcut(_ icon: String, _ title: String, _ address: String) -> some View {
        Button { page.go(address) } label: {
            HStack { Image(systemName: icon).foregroundStyle(Color.pollen); Text(title).lineLimit(1) }
                .padding(.horizontal, 14).frame(height: 36).background(Color.night.opacity(0.64), in: Capsule())
        }.buttonStyle(.plain).onHover { browser.dns.hover(address,inside:$0) }
    }
}
