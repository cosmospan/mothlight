import AppKit
import WebKit

@MainActor final class Browser: ObservableObject {
    @Published var pages = [Page()]
    @Published var index = 0
    @Published var focus = UUID()
    @Published var info = false
    @Published var find = false
    @Published var showingTabs = false
    @Published var live = 0
    @Published var sleeping = 0
    @Published var saver = false { didSet { scheduleTrim() } }
    @Published var pressure: UInt8 = 0
    @Published var favorites: [String] = []
    let dns = DNS()
    let store = WKWebsiteDataStore.nonPersistent()
    private var tick: UInt64 = 0
    private var trim: Task<Void, Never>?
    private var source: DispatchSourceMemoryPressure?
    private var inputObserver: Any?
    var current: Page { pages[index] }
    var budget: Int {
        max(1, Int(ml_budget(ProcessInfo.processInfo.physicalMemory >> 30, pressure, saver ? 1 : 0)))
    }

    init(isolated: Bool = false) {
        if !isolated { favorites = UserDefaults.standard.stringArray(forKey:"bookmarks") ?? [] }
        current.browser = self
        let pressureSource = DispatchSource.makeMemoryPressureSource(eventMask: [.normal,.warning,.critical], queue: .main)
        pressureSource.setEventHandler { [weak self] in
            guard let self, let state = self.source?.data else { return }
            self.pressure = state.contains(.critical) ? 2 : state.contains(.warning) ? 1 : 0
            self.scheduleTrim()
        }
        source = pressureSource
        pressureSource.activate()
        inputObserver = NSEvent.addLocalMonitorForEvents(matching: [.keyDown,.leftMouseDown,.rightMouseDown]) { [weak self] event in
            if let self, let web = self.current.web, let window = event.window {
                let hit = event.type == .keyDown ? window.firstResponder as? NSView :
                    window.contentView?.hitTest(event.locationInWindow)
                if let hit, hit === web || hit.isDescendant(of: web) { self.current.protected = true }
            }
            return event
        }
    }

    func bookmark() {
        let url = current.address
        guard !url.isEmpty else { return }
        if favorites.contains(url) { favorites.removeAll { $0 == url } }
        else { favorites.insert(url,at: 0) }
        UserDefaults.standard.set(favorites,forKey:"bookmarks")
    }

    func select(_ n: Int) {
        guard pages.indices.contains(n) else { return }
        index = n
        tick += 1
        current.visited = tick
        if current.sleeping { current.go(current.address) }
        find = false
        scheduleTrim()
    }
    func add(_ address: String? = nil) {
        guard pages.count < 64 else { current.error = "Close a tab to open another."; return }
        let tab = Page()
        tab.browser = self
        pages.append(tab)
        select(pages.count-1)
        if let address { tab.go(address) }
    }
    func close(_ n: Int) {
        guard pages.indices.contains(n) else { return }
        pages[n].clear()
        if pages.count == 1 { return }
        if n < index || index == pages.count-1 { index -= 1 }
        pages.remove(at: n)
        select(index)
    }
    func scheduleTrim() {
        trim?.cancel()
        trim = Task { [weak self] in
            await Task.yield()
            guard !Task.isCancelled else { return }
            await self?.trimNow()
        }
    }
    func trimNow() async {
        var skipped = Set<UUID>()
        while !Task.isCancelled && pages.filter({ $0.web != nil }).count > budget {
            let stamps = pages.map(\.visited)
            let flags: [UInt8] = pages.map { $0.eligible && !skipped.contains($0.id) ? 1 : 0 }
            let choice = Int(ml_victim(stamps,stamps.count,flags,flags.count,UInt64(index)))
            guard choice > 0, choice <= pages.count else { break }
            let candidate = pages[choice-1]
            skipped.insert(candidate.id)
            guard let web = candidate.web else { continue }
            let playback = await web.requestMediaPlaybackState()
            guard !Task.isCancelled, current !== candidate, candidate.web === web, candidate.eligible,
                  playback == .none, web.cameraCaptureState == .none, web.microphoneCaptureState == .none else { continue }
            candidate.sleep()
        }
        let active = pages.filter { $0.web != nil }.count
        let asleep = pages.filter(\.sleeping).count
        if active != live { live = active }
        if asleep != sleeping { sleeping = asleep }
    }
}
