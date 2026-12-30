import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
    static let pollen = Color(hex: 0xFFD28F)
    static let night = Color(hex: 0x10191D)
    static let mist = Color(hex: 0xB3C6C6)
}

// Original symmetrical moth. The same paths are used for the app and tab icons.
struct Moth: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.translateBy(x: size.width/2, y: size.height/2)
            let scale = min(size.width/200, size.height/140)
            ctx.scaleBy(x: scale, y: scale)
            let ink = Color(hex: 0x19272B)
            for direction in [-1.0, 1.0] {
                var c = ctx
                c.scaleBy(x: direction, y: 1)
                func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
                var lower = Path()
                lower.move(to: p(2,3))
                lower.addCurve(to: p(51,46), control1: p(7,19), control2: p(30,58))
                lower.addCurve(to: p(64,4), control1: p(65,35), control2: p(44,24))
                lower.closeSubpath()
                c.fill(lower, with: .linearGradient(Gradient(colors: [.pollen,Color(hex: 0xB96B41)]),
                                                    startPoint: p(45,48), endPoint: p(29,5)))
                var wing = Path()
                wing.move(to: p(5, -8))
                wing.addCurve(to: p(96,-43), control1: p(29,-19), control2: p(52,-49))
                wing.addCurve(to: p(68,15), control1: p(90,-14), control2: p(85,3))
                wing.addCurve(to: p(5,6), control1: p(46,31), control2: p(31,2))
                wing.closeSubpath()
                c.fill(wing, with: .linearGradient(Gradient(colors: [Color(hex: 0xFFEDB7),.pollen,Color(hex: 0xCD8152)]),
                                                   startPoint: p(60,-43), endPoint: p(35,23)))
                c.stroke(wing, with: .color(ink), lineWidth: 2.4)
                var vein = Path()
                vein.move(to: p(6,0))
                vein.addQuadCurve(to: p(93,-41), control: p(54,-4))
                vein.move(to: p(52,18))
                vein.addQuadCurve(to: p(92,-40), control: p(55,-12))
                vein.move(to: p(24,7))
                vein.addQuadCurve(to: p(43,47), control: p(31,37))
                c.stroke(vein, with: .color(ink), lineWidth: 1.8)
                c.fill(Path(ellipseIn: CGRect(x: 42, y: -23, width: 11, height: 11)), with: .color(ink))
                c.fill(Path(ellipseIn: CGRect(x: 37, y: 23, width: 8, height: 8)), with: .color(ink))
                var antenna = Path()
                antenna.move(to: p(1,-8))
                antenna.addQuadCurve(to: p(23,-38), control: p(3,-29))
                c.stroke(antenna, with: .color(.pollen), lineWidth: 2)
                c.fill(Path(ellipseIn: CGRect(x: 19,y: -41,width: 6,height: 6)), with: .color(.pollen))
            }
            let body = Path(ellipseIn: CGRect(x: -6, y: -14, width: 12, height: 52))
            ctx.fill(body, with: .color(.pollen))
            ctx.stroke(body, with: .color(ink), lineWidth: 2.5)
        }
    }
}

struct Dusk: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let box = Path(CGRect(origin: .zero, size: size))
            context.fill(box, with: .linearGradient(Gradient(colors: [Color(hex: 0x0C171F), Color(hex: 0x1B3A41),
                  Color(hex: 0x486863), Color(hex: 0xC39266)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            context.fill(box, with: .radialGradient(Gradient(colors: [Color.night.opacity(0.6), .clear]),
                                                   center: CGPoint(x: w*0.5,y: h*0.5), startRadius: 0, endRadius: h*0.66))
            var seed: UInt64 = 230
            func rand() -> Double {
                seed = seed &* 6364136223846793005 &+ 1
                return Double(seed >> 32) / Double(UInt32.max)
            }
            for _ in 0..<Int(w*0.32) {
                let x = rand()*w, y = rand()*h*0.76, r = rand()*1.65+0.35
                if abs(x-w/2) < 208 && y > h*0.21 { continue }
                context.fill(Path(ellipseIn: CGRect(x:x,y:y,width:r,height:r)), with: .color(.pollen.opacity(0.15+rand()*0.64)))
            }
            let fade = [0x385756,0x264948,0x173638,0x10292C,0x0B1C20,0x09161B] as [UInt32]
            for (layer, shade) in fade.enumerated() {
                var ridge = Path(), trees = Path()
                ridge.move(to: CGPoint(x: 0, y: h))
                let t = Double(layer)
                let phase = rand()*7
                for x in stride(from: 0.0, through: w+3, by: 2) {
                    let side = abs(x/w-0.5)*2
                    let slope = 0.82+0.039*t - side*(0.29-t*0.017)
                    let waviness = sin(x/95+phase)*0.037 + sin(x/39+phase)*0.012 + sin(x/14+t)*0.005
                    let y = h*(slope+waviness) - rand()*3
                    ridge.addLine(to: CGPoint(x:x, y:y))
                    if layer >= 2 && rand() > 0.39 {
                        let height = (4+rand()*5)*(t-1)*(0.5+side)
                        let width = height*0.17
                        for level in 0..<3 {
                            let base = y-height*Double(level)*0.22
                            let dx = width*(1-Double(level)*0.22)
                            trees.move(to: CGPoint(x:x-dx,y:base))
                            trees.addLine(to: CGPoint(x:x,y:base-height*0.6))
                            trees.addLine(to: CGPoint(x:x+dx,y:base))
                            trees.closeSubpath()
                        }
                    }
                }
                ridge.addLine(to: CGPoint(x:w, y:h))
                ridge.addLine(to: CGPoint(x:0, y:h))
                ridge.closeSubpath()
                context.fill(ridge, with: .color(Color(hex:shade)))
                context.fill(trees, with: .color(Color(hex:shade)))
            }
        }.allowsHitTesting(false)
    }
}
