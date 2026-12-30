import AppKit
import SwiftUI

@main struct Icon {
    @MainActor static func main() throws {
        let dir = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for size in [16,32,128,256,512] {
            for scale in [1,2] {
                let art = ZStack {
                    RoundedRectangle(cornerRadius: 95)
                        .fill(LinearGradient(colors: [Color(hex: 0x305358),.night], startPoint: .top, endPoint: .bottom))
                        .frame(width: 430,height: 430)
                    Circle().stroke(Color.pollen.opacity(0.5), lineWidth: 3).frame(width: 300)
                    Moth().frame(width: 374,height: 260)
                }.frame(width: 512, height: 512)
                let renderer = ImageRenderer(content: art)
                renderer.scale = Double(size*scale)/512
                let image = NSBitmapImageRep(cgImage: renderer.cgImage!)
                let path = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
                try image.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(path))
            }
        }
    }
}
