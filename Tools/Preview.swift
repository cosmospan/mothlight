import AppKit
import SwiftUI

// Render a fresh offline start page without reading a running browser window.
@main struct Preview {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let circuit = Circuit()
        let content = Home(circuit: circuit, page: Page(), info: {})
            .environment(\.colorScheme, .dark)
            .frame(width: 1080,height: 600)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1.5
        let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!)
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath:"Docs/start.png"))
    }
}
