import AppKit
import SwiftUI

@main struct Boot {
    @MainActor static func main() {
        let app = NSApplication.shared
        let args = CommandLine.arguments
        if args.contains("--check-tor") || args.contains("--mock-socks") {
            let probe = Probe()
            app.setActivationPolicy(.accessory)
            DispatchQueue.main.async { probe.run(args.contains("--check-tor") ? "--check-tor" : args.last!) }
            app.run()
            exit(1)
        }
        let delegate = WindowHost()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor final class WindowHost: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let browser = Browser()
    private var window: NSWindow!
    func applicationDidFinishLaunching(_ notification: Notification) {
        let root = BrowserView(browser: browser, circuit: browser.circuit)
        let screen = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1200, height: 800)
        let rect = NSRect(x: 0, y: 0, width: min(screen.width-50,1140), height: min(screen.height-50,760))
        window = NSWindow(contentRect: rect, styleMask: [.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = "Mothlight"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 740,height: 575)
        window.delegate = self
        window.contentView = NSHostingView(rootView: root.ignoresSafeArea())
        window.center()
        menus()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { browser.circuit.end() }

    private func menus() {
        let bar = NSMenu()
        func menu(_ title: String) -> NSMenu {
            let item = NSMenuItem()
            let sub = NSMenu(title: title)
            bar.addItem(item)
            item.submenu = sub
            return sub
        }
        let app = menu("Mothlight")
        app.addItem(withTitle: "About Mothlight",action: #selector(info),keyEquivalent: "").target = self
        app.addItem(.separator())
        app.addItem(withTitle:"Hide Mothlight",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        app.addItem(withTitle:"Quit Mothlight",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let file = menu("File")
        file.addItem(withTitle:"New Tab",action:#selector(newTab),keyEquivalent:"t").target = self
        file.addItem(withTitle:"Close Tab",action:#selector(closeTab),keyEquivalent:"w").target = self
        file.addItem(withTitle:"Focus Address",action:#selector(focus),keyEquivalent:"l").target = self
        file.addItem(withTitle:"Reload",action:#selector(reload),keyEquivalent:"r").target = self
        let edit = menu("Edit")
        for (name,key,action) in [("Undo","z","undo:"),("Cut","x","cut:"),("Copy","c","copy:"),
                                  ("Paste","v","paste:"),("Select All","a","selectAll:")] {
            edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
        }
        NSApp.mainMenu = bar
    }
    @objc func info() { browser.info = true }
    @objc func newTab() { browser.add() }
    @objc func closeTab() {
        if browser.pages.count == 1 { window.performClose(nil) }
        else { browser.close(browser.index) }
    }
    @objc func focus() { browser.focus = UUID() }
    @objc func reload() { if browser.circuit.canBrowse { browser.current.web?.reload() } }
}
