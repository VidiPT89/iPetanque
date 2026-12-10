import SwiftUI

/// A small portrait of each rival, drawn in code.
struct PortraitView: View {
    let persona: RivalPersona
    var size: CGFloat = 56
    var thinking = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !thinking || reduceMotion)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, sz in
                draw(ctx, size: sz, sway: thinking && !reduceMotion ? sin(t * 2.2) * 0.06 : 0)
            }
        }
        .frame(width: size, height: size)
        .background(Circle().fill(background))
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1.5))
        .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
        .accessibilityLabel(persona.name)
    }

    private var background: LinearGradient {
        let c: (UInt32, UInt32) = {
            switch persona {
            case .joaquim: return (0x9CC5E8, 0x5E8FBF)
            case .chico: return (0xA8D08A, 0x5E8E3E)
            case .odete: return (0xE8B4C8, 0xB86E8E)
            case .marcel: return (0xF6C27A, 0xD9822B)
            }
        }()
        return LinearGradient(colors: [Color(hex: c.0), Color(hex: c.1)], startPoint: .top, endPoint: .bottom)
    }

    private func draw(_ ctx: GraphicsContext, size: CGSize, sway: Double) {
        let w = size.width
        var c = ctx
        c.translateBy(x: w / 2, y: w * 0.62)
        c.rotate(by: .radians(sway))
        c.translateBy(x: -w / 2, y: -w * 0.62)
        let skin: Color = persona == .chico ? Color(hex: 0xC98E62) : persona == .marcel ? Color(hex: 0xE9B48C) : Color(hex: 0xF1C7A2)
        let shirt: Color = {
            switch persona {
            case .joaquim: return Color(hex: 0x6B7A8C)
            case .chico: return Color(hex: 0xF4F1E8)
            case .odete: return Color(hex: 0x6E3A5E)
            case .marcel: return Color(hex: 0x1F3A68)
            }
        }()
        // Shoulders.
        c.fill(Path(ellipseIn: CGRect(x: w * 0.12, y: w * 0.78, width: w * 0.76, height: w * 0.5)), with: .color(shirt))
        if persona == .marcel {
            for k in 0..<4 {
                c.fill(Path(CGRect(x: w * 0.12, y: w * (0.84 + Double(k) * 0.07), width: w * 0.76, height: w * 0.028)), with: .color(.white))
            }
        }
        // Neck and face.
        c.fill(Path(CGRect(x: w * 0.42, y: w * 0.62, width: w * 0.16, height: w * 0.2)), with: .color(skin))
        c.fill(Path(ellipseIn: CGRect(x: w * 0.28, y: w * 0.26, width: w * 0.44, height: w * 0.5)), with: .color(skin))
        // Ears.
        c.fill(Path(ellipseIn: CGRect(x: w * 0.25, y: w * 0.45, width: w * 0.07, height: w * 0.11)), with: .color(skin))
        c.fill(Path(ellipseIn: CGRect(x: w * 0.68, y: w * 0.45, width: w * 0.07, height: w * 0.11)), with: .color(skin))
        // Eyes and a smile.
        for x in [0.41, 0.59] {
            c.fill(Path(ellipseIn: CGRect(x: w * (x - 0.025), y: w * 0.47, width: w * 0.05, height: w * 0.055)), with: .color(Color(hex: 0x2A2420)))
        }
        var mouth = Path()
        mouth.move(to: CGPoint(x: w * 0.43, y: w * 0.64))
        mouth.addQuadCurve(to: CGPoint(x: w * 0.57, y: w * 0.64), control: CGPoint(x: w * 0.5, y: w * 0.69))
        c.stroke(mouth, with: .color(Color(hex: 0x7A3A2A)), lineWidth: w * 0.02)
        c.fill(Path(ellipseIn: CGRect(x: w * 0.33, y: w * 0.56, width: w * 0.07, height: w * 0.04)), with: .color(Color(hex: 0xE88A7A, opacity: 0.45)))
        c.fill(Path(ellipseIn: CGRect(x: w * 0.6, y: w * 0.56, width: w * 0.07, height: w * 0.04)), with: .color(Color(hex: 0xE88A7A, opacity: 0.45)))

        switch persona {
        case .joaquim:
            // White moustache and a flat cap.
            c.fill(Path(ellipseIn: CGRect(x: w * 0.4, y: w * 0.585, width: w * 0.2, height: w * 0.05)), with: .color(Color(hex: 0xF2F2F2)))
            var cap = Path()
            cap.move(to: CGPoint(x: w * 0.26, y: w * 0.4))
            cap.addQuadCurve(to: CGPoint(x: w * 0.74, y: w * 0.38), control: CGPoint(x: w * 0.5, y: w * 0.12))
            cap.addLine(to: CGPoint(x: w * 0.8, y: w * 0.42))
            cap.addLine(to: CGPoint(x: w * 0.26, y: w * 0.42))
            c.fill(cap, with: .color(Color(hex: 0x5A5A5E)))
        case .chico:
            // Stubble and a straw hat.
            c.fill(Path(ellipseIn: CGRect(x: w * 0.34, y: w * 0.58, width: w * 0.32, height: w * 0.17)), with: .color(Color(hex: 0x6A4A34, opacity: 0.25)))
            c.fill(Path(ellipseIn: CGRect(x: w * 0.14, y: w * 0.34, width: w * 0.72, height: w * 0.12)), with: .color(Color(hex: 0xE3C27A)))
            c.fill(Path(roundedRect: CGRect(x: w * 0.3, y: w * 0.17, width: w * 0.4, height: w * 0.22), cornerRadius: w * 0.08), with: .color(Color(hex: 0xEDD08E)))
            c.fill(Path(CGRect(x: w * 0.3, y: w * 0.31, width: w * 0.4, height: w * 0.05)), with: .color(Color(hex: 0xB0502E)))
        case .odete:
            // A grey bun, glasses and pearls.
            c.fill(Path(ellipseIn: CGRect(x: w * 0.4, y: w * 0.12, width: w * 0.2, height: w * 0.17)), with: .color(Color(hex: 0xC8C8CC)))
            var hair = Path()
            hair.move(to: CGPoint(x: w * 0.27, y: w * 0.5))
            hair.addQuadCurve(to: CGPoint(x: w * 0.73, y: w * 0.5), control: CGPoint(x: w * 0.5, y: w * 0.1))
            hair.addQuadCurve(to: CGPoint(x: w * 0.27, y: w * 0.5), control: CGPoint(x: w * 0.5, y: w * 0.3))
            c.fill(hair, with: .color(Color(hex: 0xD4D4D8)))
            for x in [0.41, 0.59] {
                c.stroke(Path(ellipseIn: CGRect(x: w * (x - 0.06), y: w * 0.44, width: w * 0.12, height: w * 0.1)), with: .color(Color(hex: 0x3A2A30)), lineWidth: w * 0.018)
            }
            for x in [0.29, 0.71] {
                c.fill(Path(ellipseIn: CGRect(x: w * (x - 0.02), y: w * 0.56, width: w * 0.04, height: w * 0.04)), with: .color(.white))
            }
        case .marcel:
            // A black moustache and a navy beret.
            var stache = Path()
            stache.move(to: CGPoint(x: w * 0.38, y: w * 0.61))
            stache.addQuadCurve(to: CGPoint(x: w * 0.5, y: w * 0.585), control: CGPoint(x: w * 0.44, y: w * 0.56))
            stache.addQuadCurve(to: CGPoint(x: w * 0.62, y: w * 0.61), control: CGPoint(x: w * 0.56, y: w * 0.56))
            stache.addQuadCurve(to: CGPoint(x: w * 0.38, y: w * 0.61), control: CGPoint(x: w * 0.5, y: w * 0.62))
            c.fill(stache, with: .color(Color(hex: 0x1E1612)))
            c.fill(Path(ellipseIn: CGRect(x: w * 0.22, y: w * 0.2, width: w * 0.58, height: w * 0.2)), with: .color(Color(hex: 0x1C2440)))
            c.fill(Path(CGRect(x: w * 0.49, y: w * 0.16, width: w * 0.03, height: w * 0.06)), with: .color(Color(hex: 0x1C2440)))
        }
    }
}
