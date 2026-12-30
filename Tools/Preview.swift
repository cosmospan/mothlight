import AppKit
import SwiftUI

// Only render a new empty session. No running windows or bookmarks are read.
@main struct Preview {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let browser = Browser(isolated:true)
        let view = NSHostingView(rootView:Home(browser:browser,page:browser.current)
            .environment(\.colorScheme, .dark).frame(width:1080,height:600))
        let size = NSRect(x:0, y:0, width:1080,height:600)
        let window = NSWindow(contentRect:size,styleMask:[.borderless],backing:.buffered,defer:false)
        window.appearance = NSAppearance(named:.darkAqua)
        window.contentView = view
        window.display()
        view.layoutSubtreeIfNeeded()
        let bitmap = view.bitmapImageRepForCachingDisplay(in:size)!
        view.cacheDisplay(in:size,to:bitmap)
        try bitmap.representation(using:.png,properties:[:])!.write(to: URL(fileURLWithPath:"Docs/start.png"))
    }
}
