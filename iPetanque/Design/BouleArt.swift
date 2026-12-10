import SwiftUI
import UIKit

/// How a set of boules looks. Drawn in code; never changes the throw.
struct BouleLook {
    var light: UInt32
    var mid: UInt32
    var dark: UInt32
    var grooves: [Groove]
    var stars = false

    /// A line around the boule: the circle where the plane `n·p = offset` meets the unit sphere.
    struct Groove {
        var n: (Double, Double, Double)
        var offset: Double
        var wave = 0.0
    }

    static func of(_ set: BouleSet) -> BouleLook {
        let tilt = (0.32, 0.78, 0.54)
        let steel = (UInt32(0xE6EBF0), UInt32(0x8C96A2), UInt32(0x2E343C))
        switch set {
        case .smooth:
            return BouleLook(light: steel.0, mid: steel.1, dark: steel.2, grooves: [])
        case .single:
            return BouleLook(light: steel.0, mid: steel.1, dark: steel.2, grooves: [Groove(n: tilt, offset: 0)])
        case .double:
            return BouleLook(light: steel.0, mid: steel.1, dark: steel.2,
                             grooves: [Groove(n: tilt, offset: 0.17), Groove(n: tilt, offset: -0.17)])
        case .blued:
            return BouleLook(light: 0x7A8494, mid: 0x30353F, dark: 0x0B0D11,
                             grooves: [Groove(n: tilt, offset: 0), Groove(n: tilt, offset: 0.32), Groove(n: tilt, offset: -0.32)])
        case .bronze:
            return BouleLook(light: 0xF6D6A2, mid: 0xB17C3C, dark: 0x452A10, grooves: [Groove(n: tilt, offset: 0)])
        case .chrome:
            return BouleLook(light: 0xFFFFFF, mid: 0xB4BFCA, dark: 0x1F242A,
                             grooves: [Groove(n: (0.0, 0.7, 0.71), offset: 0), Groove(n: (0.71, -0.5, 0.5), offset: 0)])
        case .waves:
            return BouleLook(light: steel.0, mid: steel.1, dark: steel.2, grooves: [Groove(n: tilt, offset: 0, wave: 0.13)])
        case .stars:
            return BouleLook(light: 0xDCE3EC, mid: 0x7E8A98, dark: 0x262C34, grooves: [], stars: true)
        case .copper:
            return BouleLook(light: 0xFAC2A0, mid: 0xC1653A, dark: 0x4A1B0C,
                             grooves: [Groove(n: tilt, offset: 0.17), Groove(n: tilt, offset: -0.17)])
        case .titanium:
            return BouleLook(light: 0xC4DCF6, mid: 0x4C77A8, dark: 0x122236, grooves: [Groove(n: tilt, offset: 0)])
        case .oldGold:
            return BouleLook(light: 0xFFEBB0, mid: 0xC99B3B, dark: 0x50360B, grooves: [Groove(n: tilt, offset: 0)], stars: true)
        case .algarve:
            return BouleLook(light: 0xFFDDB0, mid: 0xE08A2A, dark: 0x4E2408,
                             grooves: [Groove(n: (0.0, 0.7, 0.71), offset: 0), Groove(n: (0.71, -0.5, 0.5), offset: 0),
                                       Groove(n: (-0.71, -0.5, 0.5), offset: 0), Groove(n: (0.0, -0.2, 0.98), offset: 0)])
        }
    }
}

/// The rival's set always differs from the player's in its grooves, not only in colour.
extension BouleSet {
    var rivalSet: BouleSet { self == .blued ? .chrome : .blued }

    var nameKey: L10n.Key {
        switch self {
        case .smooth: return .setSmooth
        case .single: return .setSingle
        case .double: return .setDouble
        case .blued: return .setBlued
        case .bronze: return .setBronze
        case .chrome: return .setChrome
        case .waves: return .setWaves
        case .stars: return .setStars
        case .copper: return .setCopper
        case .titanium: return .setTitanium
        case .oldGold: return .setOldGold
        case .algarve: return .setAlgarve
        }
    }
}

/// Textures for boules and the jack, drawn once and cached.
@MainActor
enum BouleArt {
    static let size: CGFloat = 128
    static let rollFrames = 24

    private static var baseCache: [BouleSet: UIImage] = [:]
    private static var grooveCache: [String: UIImage] = [:]
    private static var iconCache: [String: UIImage] = [:]
    private static var jackImage: UIImage?
    private static var highlightImage: UIImage?
    private static var shadowImage: UIImage?
    private static var ringImage: UIImage?

    /// The shaded steel ball, lit from above.
    static func base(_ set: BouleSet) -> UIImage {
        if let c = baseCache[set] { return c }
        let look = BouleLook.of(set)
        let img = render { ctx, rect in
            drawSteel(ctx, rect: rect, look: look)
        }
        baseCache[set] = img
        return img
    }

    /// The grooves at one moment of the roll.
    static func grooves(_ set: BouleSet, frame: Int) -> UIImage? {
        let look = BouleLook.of(set)
        guard !look.grooves.isEmpty || look.stars else { return nil }
        let f = ((frame % rollFrames) + rollFrames) % rollFrames
        let key = "\(set.rawValue).\(f)"
        if let c = grooveCache[key] { return c }
        let angle = Double(f) / Double(rollFrames) * 2 * .pi
        let img = render { ctx, rect in
            drawGrooves(ctx, rect: rect, look: look, roll: angle)
        }
        grooveCache[key] = img
        return img
    }

    /// The wooden jack.
    static var jack: UIImage {
        if let j = jackImage { return j }
        let img = render { ctx, rect in
            let c = CGPoint(x: rect.midX, y: rect.midY)
            let r = rect.width / 2 - 1
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            ctx.clip()
            let colors = [UIColor(hex: 0xFFD27A).cgColor, UIColor(hex: 0xF99C00).cgColor, UIColor(hex: 0xA54E00).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1])!
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: c.x - r * 0.35, y: c.y - r * 0.4), startRadius: 0,
                                   endCenter: c, endRadius: r * 1.05, options: [.drawsAfterEndLocation])
            // Wood grain.
            ctx.setStrokeColor(UIColor(hex: 0x8A3E00, alpha: 0.28).cgColor)
            ctx.setLineWidth(r * 0.05)
            for k in 0..<5 {
                let rr = r * (0.3 + CGFloat(k) * 0.22)
                ctx.addArc(center: CGPoint(x: c.x + r * 0.5, y: c.y + r * 0.35), radius: rr, startAngle: 2.6, endAngle: 4.4, clockwise: false)
                ctx.strokePath()
            }
            ctx.restoreGState()
        }
        jackImage = img
        return img
    }

    /// A soft specular spot, rotated towards the sun in the scene.
    static var highlight: UIImage {
        if let h = highlightImage { return h }
        let img = render { ctx, rect in
            let c = CGPoint(x: rect.midX - rect.width * 0.17, y: rect.midY - rect.height * 0.22)
            let colors = [UIColor(white: 1, alpha: 0.95).cgColor, UIColor(white: 1, alpha: 0.35).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.35, 1])!
            ctx.saveGState()
            ctx.translateBy(x: c.x, y: c.y)
            ctx.scaleBy(x: 1.35, y: 0.8)
            ctx.rotate(by: -0.6)
            ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: rect.width * 0.17, options: [])
            ctx.restoreGState()
        }
        highlightImage = img
        return img
    }

    /// A soft round shadow.
    static var shadow: UIImage {
        if let s = shadowImage { return s }
        let img = render { ctx, rect in
            let colors = [UIColor(white: 0, alpha: 0.6).cgColor, UIColor(white: 0, alpha: 0.28).cgColor, UIColor(white: 0, alpha: 0).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1])!
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0,
                                   endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: rect.width / 2, options: [])
        }
        shadowImage = img
        return img
    }

    /// A thin ring, for the point holder and the rings around the jack.
    static var ring: UIImage {
        if let r = ringImage { return r }
        let img = render { ctx, rect in
            ctx.setStrokeColor(UIColor.white.cgColor)
            ctx.setLineWidth(rect.width * 0.06)
            ctx.strokeEllipse(in: rect.insetBy(dx: rect.width * 0.05, dy: rect.width * 0.05))
        }
        ringImage = img
        return img
    }

    /// The boule as one picture, for menus and the scoreboard.
    static func icon(_ set: BouleSet, frame: Int = 3) -> UIImage {
        let key = "\(set.rawValue).\(frame)"
        if let c = iconCache[key] { return c }
        let base = base(set)
        let grooves = grooves(set, frame: frame)
        let hi = highlight
        let img = render { _, rect in
            base.draw(in: rect)
            grooves?.draw(in: rect)
            hi.draw(in: rect, blendMode: .screen, alpha: 0.9)
        }
        iconCache[key] = img
        return img
    }

    // MARK: Drawing

    private static func render(_ draw: (CGContext, CGRect) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let rect = CGRect(x: 0, y: 0, width: size, height: size)
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { r in
            draw(r.cgContext, rect)
        }
    }

    private static func drawSteel(_ ctx: CGContext, rect: CGRect, look: BouleLook) {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = rect.width / 2 - 1
        let disc = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
        let space = CGColorSpaceCreateDeviceRGB()
        ctx.saveGState()
        ctx.addEllipse(in: disc)
        ctx.clip()

        // Environment: sky above, warm ground below, a soft horizon a little under the middle.
        let sky = [UIColor(hex: look.light).cgColor, UIColor(hex: look.mid).cgColor] as CFArray
        let skyG = CGGradient(colorsSpace: space, colors: sky, locations: [0, 1])!
        ctx.drawLinearGradient(skyG, start: CGPoint(x: c.x, y: c.y - r), end: CGPoint(x: c.x, y: c.y + r * 0.12), options: [])
        let groundTop = UIColor(hex: look.dark).blended(with: UIColor(hex: 0x6B4A2A), 0.25)
        let ground = [groundTop.cgColor, UIColor(hex: look.mid).blended(with: UIColor(hex: 0xA07850), 0.3).cgColor] as CFArray
        let groundG = CGGradient(colorsSpace: space, colors: ground, locations: [0, 1])!
        let horizon = c.y + r * 0.12
        ctx.saveGState()
        let lower = UIBezierPath()
        lower.move(to: CGPoint(x: c.x - r, y: horizon))
        lower.addQuadCurve(to: CGPoint(x: c.x + r, y: horizon), controlPoint: CGPoint(x: c.x, y: horizon + r * 0.2))
        lower.addLine(to: CGPoint(x: c.x + r, y: c.y + r))
        lower.addLine(to: CGPoint(x: c.x - r, y: c.y + r))
        lower.close()
        ctx.addPath(lower.cgPath)
        ctx.clip()
        ctx.drawLinearGradient(groundG, start: CGPoint(x: c.x, y: horizon), end: CGPoint(x: c.x, y: c.y + r), options: [])
        ctx.restoreGState()

        // Metal darkens towards the rim.
        let rim = [UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 0.08).cgColor, UIColor(hex: look.dark, alpha: 0.85).cgColor] as CFArray
        let rimG = CGGradient(colorsSpace: space, colors: rim, locations: [0, 0.62, 1])!
        ctx.drawRadialGradient(rimG, startCenter: CGPoint(x: c.x - r * 0.15, y: c.y - r * 0.2), startRadius: 0,
                               endCenter: c, endRadius: r, options: [.drawsAfterEndLocation])
        // A bounce of light from the ground along the bottom edge.
        let bounce = [UIColor(white: 1, alpha: 0).cgColor, UIColor(hex: 0xFFE2B8, alpha: 0.32).cgColor] as CFArray
        let bounceG = CGGradient(colorsSpace: space, colors: bounce, locations: [0, 1])!
        ctx.saveGState()
        ctx.addEllipse(in: disc)
        ctx.addEllipse(in: disc.insetBy(dx: r * 0.1, dy: r * 0.1).offsetBy(dx: 0, dy: -r * 0.08))
        ctx.clip(using: .evenOdd)
        ctx.drawLinearGradient(bounceG, start: CGPoint(x: c.x, y: c.y + r * 0.2), end: CGPoint(x: c.x, y: c.y + r), options: [])
        ctx.restoreGState()
        // Fine brushed texture.
        ctx.setStrokeColor(UIColor(white: 1, alpha: 0.05).cgColor)
        ctx.setLineWidth(0.6)
        var k: CGFloat = -r
        while k < r {
            ctx.move(to: CGPoint(x: c.x - r, y: c.y + k))
            ctx.addLine(to: CGPoint(x: c.x + r, y: c.y + k + r * 0.3))
            k += 3
        }
        ctx.strokePath()
        ctx.restoreGState()
        // Crisp outline.
        ctx.setStrokeColor(UIColor(hex: look.dark, alpha: 0.9).cgColor)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: disc.insetBy(dx: 0.6, dy: 0.6))
    }

    private static func drawGrooves(_ ctx: CGContext, rect: CGRect, look: BouleLook, roll: Double) {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = Double(rect.width / 2 - 1)
        let cr = cos(roll), sr = sin(roll)
        // Rolling forward on screen (up) turns the ball about the screen x axis.
        func project(_ p: (Double, Double, Double)) -> (CGPoint, Double) {
            let y = p.1 * cr - p.2 * sr
            let z = p.1 * sr + p.2 * cr
            return (CGPoint(x: c.x + CGFloat(p.0 * r), y: c.y - CGFloat(y * r)), z)
        }
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: c.x - CGFloat(r), y: c.y - CGFloat(r), width: CGFloat(r * 2), height: CGFloat(r * 2)))
        ctx.clip()
        ctx.setLineCap(.round)
        for g in look.grooves {
            let n = normalize(g.n)
            let (u, v) = basis(n)
            let rad = (1 - g.offset * g.offset).squareRoot()
            let steps = 120
            var prev: (CGPoint, Double)?
            for i in 0...steps {
                let t = Double(i) / Double(steps) * 2 * .pi
                var p = (n.0 * g.offset + rad * (u.0 * cos(t) + v.0 * sin(t)),
                         n.1 * g.offset + rad * (u.1 * cos(t) + v.1 * sin(t)),
                         n.2 * g.offset + rad * (u.2 * cos(t) + v.2 * sin(t)))
                if g.wave > 0 {
                    let w = g.wave * sin(t * 6)
                    p = normalize((p.0 + n.0 * w, p.1 + n.1 * w, p.2 + n.2 * w))
                }
                let cur = project(p)
                if let pr = prev, pr.1 > 0.02, cur.1 > 0.02 {
                    let fade = CGFloat(min(1, min(pr.1, cur.1) / 0.3))
                    // The cut: dark, with a lit lower lip.
                    ctx.setStrokeColor(UIColor(white: 0, alpha: 0.55 * fade).cgColor)
                    ctx.setLineWidth(CGFloat(r) * 0.06)
                    ctx.move(to: pr.0)
                    ctx.addLine(to: cur.0)
                    ctx.strokePath()
                    ctx.setStrokeColor(UIColor(white: 1, alpha: 0.35 * fade).cgColor)
                    ctx.setLineWidth(CGFloat(r) * 0.025)
                    ctx.move(to: CGPoint(x: pr.0.x, y: pr.0.y + CGFloat(r) * 0.035))
                    ctx.addLine(to: CGPoint(x: cur.0.x, y: cur.0.y + CGFloat(r) * 0.035))
                    ctx.strokePath()
                }
                prev = cur
            }
        }
        if look.stars {
            var rng = SeededRandom(seed: 5)
            for _ in 0..<26 {
                let z0 = rng.range(-1, 1)
                let a = rng.range(0, 2 * .pi)
                let s = (1 - z0 * z0).squareRoot()
                let (pt, z) = project((s * cos(a), s * sin(a), z0))
                guard z > 0.1 else { continue }
                let size = CGFloat(r * 0.09 * min(1, z / 0.4))
                let star = UIBezierPath()
                for k in 0..<8 {
                    let ang = Double(k) * .pi / 4 - .pi / 2
                    let rr = k % 2 == 0 ? size : size * 0.38
                    let q = CGPoint(x: pt.x + CGFloat(cos(ang)) * rr, y: pt.y + CGFloat(sin(ang)) * rr)
                    if k == 0 { star.move(to: q) } else { star.addLine(to: q) }
                }
                star.close()
                ctx.setFillColor(UIColor(white: 0, alpha: 0.5).cgColor)
                ctx.addPath(star.cgPath)
                ctx.fillPath()
            }
        }
        ctx.restoreGState()
    }

    private static func normalize(_ v: (Double, Double, Double)) -> (Double, Double, Double) {
        let l = (v.0 * v.0 + v.1 * v.1 + v.2 * v.2).squareRoot()
        return (v.0 / l, v.1 / l, v.2 / l)
    }

    private static func basis(_ n: (Double, Double, Double)) -> ((Double, Double, Double), (Double, Double, Double)) {
        let a: (Double, Double, Double) = abs(n.0) < 0.9 ? (1, 0, 0) : (0, 1, 0)
        let u = normalize((n.1 * a.2 - n.2 * a.1, n.2 * a.0 - n.0 * a.2, n.0 * a.1 - n.1 * a.0))
        let v = (n.1 * u.2 - n.2 * u.1, n.2 * u.0 - n.0 * u.2, n.0 * u.1 - n.1 * u.0)
        return (u, v)
    }
}

extension UIColor {
    func blended(with other: UIColor, _ t: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: a1 + (a2 - a1) * t)
    }
}

/// A boule for menus, cards and the scoreboard.
struct BouleIcon: View {
    let set: BouleSet
    var size: CGFloat = 28
    var frame = 3

    var body: some View {
        Image(uiImage: BouleArt.icon(set, frame: frame))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.3), radius: size * 0.08, y: size * 0.06)
            .accessibilityHidden(true)
    }
}

/// The jack for menus.
struct JackIcon: View {
    var size: CGFloat = 14

    var body: some View {
        Image(uiImage: BouleArt.jack)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.3), radius: size * 0.1, y: size * 0.08)
            .accessibilityHidden(true)
    }
}
