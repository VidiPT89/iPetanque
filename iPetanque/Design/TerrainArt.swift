import SwiftUI
import UIKit

/// The look and light of a terrain.
struct TerrainLook {
    var ground: UInt32
    var groundDark: UInt32
    var groundLight: UInt32
    var surround: UInt32
    var skyTop: UInt32
    var skyHorizon: UInt32
    var sunColor: UInt32
    /// Multiplies the ground colour: the colour of the light.
    var tint: (Double, Double, Double)
    var fog: UInt32
    /// Sun direction: azimuth from +y towards +x, and elevation, radians.
    var sunAzimuth: Double
    var sunElevation: Double
    /// Moving leaf shade on the ground, 0 for none.
    var dapple: Double
    var particles: Ambient

    enum Ambient { case dust, leaves, sand, needles, lavender }

    static func of(_ kind: TerrainKind) -> TerrainLook {
        switch kind {
        case .square:
            return TerrainLook(ground: 0xB98F5E, groundDark: 0x8E6A40, groundLight: 0xD9B98C, surround: 0xE9E4DA,
                               skyTop: 0x5E9FDB, skyHorizon: 0xE6F0F7, sunColor: 0xFFF4D8,
                               tint: (1.02, 1.0, 0.95), fog: 0xDCE8F0, sunAzimuth: 1.1, sunElevation: 0.6,
                               dapple: 0, particles: .dust)
        case .garden:
            return TerrainLook(ground: 0xC7BBA4, groundDark: 0x9A8E78, groundLight: 0xE6DECD, surround: 0x5E8A3A,
                               skyTop: 0x3D8DD9, skyHorizon: 0xCFE6F7, sunColor: 0xFFFFFF,
                               tint: (1.0, 1.0, 1.0), fog: 0xCFE2EE, sunAzimuth: -0.7, sunElevation: 1.0,
                               dapple: 0.32, particles: .leaves)
        case .beach:
            return TerrainLook(ground: 0xC9A774, groundDark: 0xA58552, groundLight: 0xE6CDA0, surround: 0xE8D3A6,
                               skyTop: 0x2D3266, skyHorizon: 0xF6A35E, sunColor: 0xFFB060,
                               tint: (1.05, 0.84, 0.68), fog: 0xF2B27A, sunAzimuth: -0.25, sunElevation: 0.12,
                               dapple: 0, particles: .sand)
        case .pines:
            return TerrainLook(ground: 0x9C7650, groundDark: 0x6E5134, groundLight: 0xBE9A70, surround: 0x6E6A3A,
                               skyTop: 0x6AA6DA, skyHorizon: 0xE3EEF3, sunColor: 0xFFF2CF,
                               tint: (0.98, 0.98, 0.9), fog: 0xD6E3DA, sunAzimuth: 1.25, sunElevation: 0.5,
                               dapple: 0.42, particles: .needles)
        case .boulodrome:
            return TerrainLook(ground: 0xC98A5A, groundDark: 0x9E6440, groundLight: 0xE2AE80, surround: 0xA77B52,
                               skyTop: 0x4C5E9C, skyHorizon: 0xF4C38A, sunColor: 0xFFD08A,
                               tint: (1.04, 0.9, 0.78), fog: 0xEBC49C, sunAzimuth: -1.0, sunElevation: 0.3,
                               dapple: 0.22, particles: .lavender)
        }
    }

    /// The direction a shadow falls on the ground, per metre of height.
    var shadowOffset: Vec2 {
        let len = min(2.4, 1 / tan(max(sunElevation, 0.15)))
        return Vec2.heading(sunAzimuth + .pi) * len
    }

    var sunDirection: Vec3 {
        Vec3(sin(sunAzimuth) * cos(sunElevation), cos(sunAzimuth) * cos(sunElevation), sin(sunElevation))
    }
}

/// Draws the ground and the scenery of each terrain, once per match.
@MainActor
enum TerrainArt {
    /// The ground picture covers x in [-8, 8] and y in [-4, 28] metres.
    static let groundMinX = -8.0
    static let groundWidth = 16.0
    static let groundMinY = -4.0
    static let groundLength = 32.0
    private static let ppm: CGFloat = 64

    /// The scenery stands as a wall at the far edge of the ground.
    static let backdropY = 28.0
    static let backdropWidth = 48.0
    static let backdropHeight = 12.0

    private static var groundCache: [String: UIImage] = [:]
    private static var backdropCache: [TerrainKind: UIImage] = [:]

    // MARK: Ground

    static func ground(_ field: TerrainField) -> UIImage {
        let key = "\(field.kind.rawValue).\(field.seed).\(field.features.count)"
        if let c = groundCache[key] { return c }
        if groundCache.count > 3 { groundCache.removeAll() }
        let look = TerrainLook.of(field.kind)
        let size = CGSize(width: groundWidth * ppm, height: groundLength * ppm)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let img = UIGraphicsImageRenderer(size: size, format: format).image { r in
            drawGround(r.cgContext, size: size, field: field, look: look)
        }
        groundCache[key] = img
        return img
    }

    /// Ground metres to picture points (y grows downwards in the picture).
    private static func px(_ p: Vec2) -> CGPoint {
        CGPoint(x: CGFloat(p.x - groundMinX) * ppm, y: CGFloat(groundMinY + groundLength - p.y) * ppm)
    }

    private static func drawGround(_ ctx: CGContext, size: CGSize, field: TerrainField, look: TerrainLook) {
        var rng = SeededRandom(seed: SeededRandom.seed(field.seed, 404))
        let kind = field.kind
        // Surroundings first, then the piste on top.
        ctx.setFillColor(UIColor(hex: look.surround).cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))
        drawSurround(ctx, size: size, kind: kind, look: look, rng: &rng)

        let pisteRect = CGRect(x: px(Vec2(-Piste.halfWidth - 0.25, 0)).x, y: px(Vec2(0, Piste.length + 0.6)).y,
                               width: CGFloat(Piste.halfWidth * 2 + 0.5) * ppm, height: CGFloat(Piste.length + 0.6 - Piste.back + 0.6) * ppm)
        ctx.saveGState()
        ctx.addRect(pisteRect)
        ctx.clip()
        ctx.setFillColor(UIColor(hex: look.ground).cgColor)
        ctx.fill(pisteRect)
        // Broad soft patches.
        for _ in 0..<70 {
            let c = CGPoint(x: pisteRect.minX + CGFloat(rng.unit()) * pisteRect.width, y: pisteRect.minY + CGFloat(rng.unit()) * pisteRect.height)
            let rad = CGFloat(rng.range(30, 120))
            let col = rng.chance(0.5) ? look.groundLight : look.groundDark
            ctx.setFillColor(UIColor(hex: col, alpha: 0.12).cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x - rad, y: c.y - rad * 0.6, width: rad * 2, height: rad * 1.2))
        }
        // The worn lane down the middle, where everyone walks and throws.
        let lane = [UIColor(hex: look.groundLight, alpha: 0).cgColor, UIColor(hex: look.groundLight, alpha: 0.22).cgColor,
                    UIColor(hex: look.groundLight, alpha: 0).cgColor] as CFArray
        let laneG = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: lane, locations: [0, 0.5, 1])!
        ctx.drawLinearGradient(laneG, start: CGPoint(x: px(Vec2(-1.2, 0)).x, y: 0), end: CGPoint(x: px(Vec2(1.2, 0)).x, y: 0), options: [])
        drawGrain(ctx, rect: pisteRect, kind: kind, look: look, rng: &rng)
        drawFeatures(ctx, field: field, look: look, rng: &rng)
        // Footprints around the circle area.
        for _ in 0..<26 {
            let p = px(Vec2(rng.range(-1.2, 1.2), rng.range(0.2, 2.4)))
            ctx.setFillColor(UIColor(hex: look.groundDark, alpha: 0.12).cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - 7, y: p.y - 14, width: 14, height: 28))
        }
        ctx.restoreGState()

        // Ropes and pegs.
        let rope = kind == .boulodrome ? UIColor(hex: 0xF4F1EA) : UIColor(hex: 0xEDE6D4)
        let corners = [Vec2(-Piste.halfWidth, Piste.back), Vec2(-Piste.halfWidth, Piste.length),
                       Vec2(Piste.halfWidth, Piste.length), Vec2(Piste.halfWidth, Piste.back)]
        ctx.setLineCap(.round)
        ctx.setStrokeColor(UIColor(white: 0, alpha: 0.25).cgColor)
        ctx.setLineWidth(5)
        ctx.move(to: px(corners[0]).applying(CGAffineTransform(translationX: 3, y: 3)))
        for c in corners.dropFirst() { ctx.addLine(to: px(c).applying(CGAffineTransform(translationX: 3, y: 3))) }
        ctx.strokePath()
        ctx.setStrokeColor(rope.cgColor)
        ctx.setLineWidth(3.5)
        ctx.move(to: px(corners[0]))
        for c in corners.dropFirst() { ctx.addLine(to: px(c)) }
        ctx.strokePath()
        var y = Piste.back
        while y <= Piste.length + 0.01 {
            for x in [-Piste.halfWidth, Piste.halfWidth] {
                let p = px(Vec2(x, y))
                ctx.setFillColor(UIColor(hex: 0x5A3A1E).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
                ctx.setFillColor(UIColor(hex: 0xA77B4F).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x - 3, y: p.y - 4, width: 6, height: 6))
            }
            y += 4
        }
    }

    private static func drawGrain(_ ctx: CGContext, rect: CGRect, kind: TerrainKind, look: TerrainLook, rng: inout SeededRandom) {
        let area = rect.width * rect.height
        func dots(_ count: Int, sizes: ClosedRange<Double>, colors: [UInt32], alpha: ClosedRange<Double>) {
            for _ in 0..<count {
                let x = rect.minX + CGFloat(rng.unit()) * rect.width
                let y = rect.minY + CGFloat(rng.unit()) * rect.height
                let s = CGFloat(rng.range(sizes.lowerBound, sizes.upperBound))
                let col = colors[rng.int(0, colors.count - 1)]
                ctx.setFillColor(UIColor(hex: col, alpha: CGFloat(rng.range(alpha.lowerBound, alpha.upperBound))).cgColor)
                ctx.fillEllipse(in: CGRect(x: x, y: y, width: s, height: s * CGFloat(rng.range(0.6, 1))))
            }
        }
        switch kind {
        case .square:
            dots(Int(area / 90), sizes: 1...3, colors: [look.groundDark, look.groundLight, 0x7A5A36], alpha: 0.2...0.5)
            // Small pebbles.
            for _ in 0..<Int(area / 2600) {
                let x = rect.minX + CGFloat(rng.unit()) * rect.width
                let y = rect.minY + CGFloat(rng.unit()) * rect.height
                let s = CGFloat(rng.range(2.5, 5.5))
                ctx.setFillColor(UIColor(white: 0, alpha: 0.18).cgColor)
                ctx.fillEllipse(in: CGRect(x: x + 1, y: y + 1.2, width: s, height: s * 0.8))
                ctx.setFillColor(UIColor(hex: [0xD8CDBA, 0xBFAF96, 0xE8E0D2][rng.int(0, 2)]).cgColor)
                ctx.fillEllipse(in: CGRect(x: x, y: y, width: s, height: s * 0.8))
            }
        case .garden:
            dots(Int(area / 22), sizes: 1.5...4.5, colors: [0xEFE8DA, 0xA89C86, 0x8A8070, 0xD3C7B0, 0xBFB29A], alpha: 0.45...0.9)
            dots(Int(area / 400), sizes: 1...2, colors: [0x5A5246], alpha: 0.4...0.7)
        case .beach:
            dots(Int(area / 60), sizes: 0.8...2, colors: [look.groundLight, look.groundDark, 0xF2E2C0], alpha: 0.25...0.5)
            // Ripples left by the wind.
            ctx.setLineWidth(2)
            var y = rect.minY
            while y < rect.maxY {
                let path = UIBezierPath()
                path.move(to: CGPoint(x: rect.minX, y: y))
                var x = rect.minX
                while x < rect.maxX {
                    path.addQuadCurve(to: CGPoint(x: x + 40, y: y + CGFloat(rng.range(-4, 4))),
                                      controlPoint: CGPoint(x: x + 20, y: y + CGFloat(rng.range(-9, 9))))
                    x += 40
                }
                ctx.setStrokeColor(UIColor(hex: look.groundDark, alpha: 0.12).cgColor)
                ctx.addPath(path.cgPath)
                ctx.strokePath()
                y += CGFloat(rng.range(14, 24))
            }
        case .pines:
            dots(Int(area / 120), sizes: 1...3, colors: [look.groundDark, look.groundLight], alpha: 0.2...0.45)
            // Pine needles: thin pale strokes.
            ctx.setLineCap(.round)
            for _ in 0..<Int(area / 70) {
                let x = rect.minX + CGFloat(rng.unit()) * rect.width
                let y = rect.minY + CGFloat(rng.unit()) * rect.height
                let a = CGFloat(rng.range(0, .pi))
                let l = CGFloat(rng.range(6, 14))
                ctx.setStrokeColor(UIColor(hex: [0xC8A06A, 0x9C7444, 0xD9B987, 0x7E5A34][rng.int(0, 3)], alpha: CGFloat(rng.range(0.45, 0.85))).cgColor)
                ctx.setLineWidth(CGFloat(rng.range(0.8, 1.6)))
                ctx.move(to: CGPoint(x: x, y: y))
                ctx.addLine(to: CGPoint(x: x + cos(a) * l, y: y + sin(a) * l))
                ctx.strokePath()
            }
        case .boulodrome:
            dots(Int(area / 70), sizes: 0.8...2.2, colors: [look.groundDark, look.groundLight, 0xB87048], alpha: 0.2...0.45)
            // Raked lines along the piste.
            var x = rect.minX
            while x < rect.maxX {
                ctx.setStrokeColor(UIColor(hex: look.groundDark, alpha: 0.08).cgColor)
                ctx.setLineWidth(2)
                ctx.move(to: CGPoint(x: x, y: rect.minY))
                ctx.addLine(to: CGPoint(x: x + CGFloat(rng.range(-6, 6)), y: rect.maxY))
                ctx.strokePath()
                x += CGFloat(rng.range(5, 9))
            }
        }
    }

    private static func drawFeatures(_ ctx: CGContext, field: TerrainField, look: TerrainLook, rng: inout SeededRandom) {
        for f in field.features {
            let c = px(f.center)
            let rx = CGFloat(f.size * f.stretch) * ppm
            let ry = CGFloat(f.size) * ppm
            if f.height < 0 {
                // A hollow: darker, soft.
                let colors = [UIColor(hex: look.groundDark, alpha: 0.5).cgColor, UIColor(hex: look.groundDark, alpha: 0).cgColor] as CFArray
                let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
                ctx.saveGState()
                ctx.translateBy(x: c.x, y: c.y)
                ctx.scaleBy(x: rx / ry, y: 1)
                ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: ry * 1.4, options: [])
                ctx.restoreGState()
            } else if field.kind == .pines && f.stretch > 1.5 {
                // A root.
                ctx.setLineCap(.round)
                ctx.setStrokeColor(UIColor(hex: 0x4A3220, alpha: 0.85).cgColor)
                ctx.setLineWidth(ry * 0.35)
                let path = UIBezierPath()
                path.move(to: CGPoint(x: c.x - rx * 1.6, y: c.y + CGFloat(rng.range(-6, 6))))
                path.addCurve(to: CGPoint(x: c.x + rx * 1.6, y: c.y + CGFloat(rng.range(-6, 6))),
                              controlPoint1: CGPoint(x: c.x - rx * 0.5, y: c.y - ry * 0.6),
                              controlPoint2: CGPoint(x: c.x + rx * 0.5, y: c.y + ry * 0.6))
                ctx.addPath(path.cgPath)
                ctx.strokePath()
                ctx.setStrokeColor(UIColor(hex: 0x8A6440, alpha: 0.6).cgColor)
                ctx.setLineWidth(ry * 0.12)
                ctx.addPath(path.cgPath)
                ctx.strokePath()
            } else {
                // A bump, with a stone or two showing.
                let colors = [UIColor(hex: look.groundLight, alpha: 0.45).cgColor, UIColor(hex: look.groundLight, alpha: 0).cgColor] as CFArray
                let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
                ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: ry * 1.3, options: [])
                for _ in 0..<rng.int(1, 3) {
                    let s = CGFloat(rng.range(5, 10))
                    let o = CGPoint(x: c.x + CGFloat(rng.range(-0.4, 0.4)) * ry, y: c.y + CGFloat(rng.range(-0.4, 0.4)) * ry)
                    ctx.setFillColor(UIColor(white: 0, alpha: 0.25).cgColor)
                    ctx.fillEllipse(in: CGRect(x: o.x + 1.5, y: o.y + 2, width: s, height: s * 0.75))
                    ctx.setFillColor(UIColor(hex: [0xCFC6B8, 0xA59B8C, 0xE3DCD0][rng.int(0, 2)]).cgColor)
                    ctx.fillEllipse(in: CGRect(x: o.x, y: o.y, width: s, height: s * 0.75))
                    ctx.setFillColor(UIColor(white: 1, alpha: 0.4).cgColor)
                    ctx.fillEllipse(in: CGRect(x: o.x + s * 0.2, y: o.y + s * 0.1, width: s * 0.35, height: s * 0.25))
                }
            }
        }
    }

    private static func drawSurround(_ ctx: CGContext, size: CGSize, kind: TerrainKind, look: TerrainLook, rng: inout SeededRandom) {
        let rect = CGRect(origin: .zero, size: size)
        switch kind {
        case .square:
            // Portuguese pavement: small white limestone cobbles with black waves.
            let s: CGFloat = 9
            var y: CGFloat = 0
            var row = 0
            while y < size.height {
                var x: CGFloat = row % 2 == 0 ? 0 : s / 2
                while x < size.width {
                    let wave = sin(Double(x) / 90 + Double(y) / 260) * 60
                    let band = abs(Double(y).truncatingRemainder(dividingBy: 360) - 180 - wave)
                    let dark = band < 22
                    let base: UInt32 = dark ? 0x2C2A28 : [0xEFEAE0, 0xE4DED2, 0xF5F1EA][rng.int(0, 2)]
                    ctx.setFillColor(UIColor(hex: base).cgColor)
                    let r = CGRect(x: x + 0.8, y: y + 0.8, width: s - 1.6, height: s - 1.6)
                    ctx.addPath(UIBezierPath(roundedRect: r, cornerRadius: 2.5).cgPath)
                    ctx.fillPath()
                    x += s
                }
                y += s
                row += 1
            }
        case .garden:
            // Grass with darker mowing stripes and a few flowers.
            var x: CGFloat = 0
            var stripe = false
            while x < size.width {
                ctx.setFillColor(UIColor(hex: stripe ? 0x5A8838 : 0x669640).cgColor)
                ctx.fill(CGRect(x: x, y: 0, width: 48, height: size.height))
                x += 48
                stripe.toggle()
            }
            for _ in 0..<12000 {
                let p = CGPoint(x: CGFloat(rng.unit()) * size.width, y: CGFloat(rng.unit()) * size.height)
                ctx.setFillColor(UIColor(hex: [0x4C7A2E, 0x78A84C, 0x3E6A26][rng.int(0, 2)], alpha: 0.6).cgColor)
                ctx.fill(CGRect(x: p.x, y: p.y, width: 1.5, height: 4))
            }
            for _ in 0..<500 {
                let p = CGPoint(x: CGFloat(rng.unit()) * size.width, y: CGFloat(rng.unit()) * size.height)
                ctx.setFillColor(UIColor(hex: [0xFFFFFF, 0xF7D23C, 0xE8749A][rng.int(0, 2)]).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x, y: p.y, width: 4, height: 4))
            }
            // A gravel path border along the piste.
            ctx.setFillColor(UIColor(hex: 0xB8AB92).cgColor)
            ctx.fill(CGRect(x: px(Vec2(-2.7, 0)).x, y: 0, width: CGFloat(5.4) * ppm, height: size.height))
        case .beach:
            for _ in 0..<40000 {
                let p = CGPoint(x: CGFloat(rng.unit()) * size.width, y: CGFloat(rng.unit()) * size.height)
                ctx.setFillColor(UIColor(hex: [0xF4E2BC, 0xD9BF8E, 0xFFF1D6][rng.int(0, 2)], alpha: 0.5).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x, y: p.y, width: 2, height: 2))
            }
            // Shells and a towel, far to the side.
            for _ in 0..<160 {
                let p = CGPoint(x: CGFloat(rng.unit()) * size.width, y: CGFloat(rng.unit()) * size.height)
                ctx.setFillColor(UIColor(hex: [0xFFFFFF, 0xF2C6B0, 0xE0D4C0][rng.int(0, 2)]).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x, y: p.y, width: 7, height: 5))
            }
            let towel = CGRect(x: px(Vec2(4.2, 0)).x, y: px(Vec2(0, 9)).y, width: 100, height: 180)
            ctx.setFillColor(UIColor(hex: 0x2B7BB9).cgColor)
            ctx.fill(towel)
            ctx.setFillColor(UIColor(hex: 0xFFFFFF).cgColor)
            var ty = towel.minY
            while ty < towel.maxY {
                ctx.fill(CGRect(x: towel.minX, y: ty, width: towel.width, height: 12))
                ty += 30
            }
        case .pines:
            for _ in 0..<30000 {
                let p = CGPoint(x: CGFloat(rng.unit()) * size.width, y: CGFloat(rng.unit()) * size.height)
                let a = CGFloat(rng.range(0, .pi))
                ctx.setStrokeColor(UIColor(hex: [0xB08A58, 0x8C6A40, 0x6E7A3A][rng.int(0, 2)], alpha: 0.7).cgColor)
                ctx.setLineWidth(1.2)
                ctx.move(to: p)
                ctx.addLine(to: CGPoint(x: p.x + cos(a) * 12, y: p.y + sin(a) * 12))
                ctx.strokePath()
            }
            // Pine cones.
            for _ in 0..<90 {
                let p = CGPoint(x: CGFloat(rng.unit()) * size.width, y: CGFloat(rng.unit()) * size.height)
                ctx.setFillColor(UIColor(hex: 0x5A3A20).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x, y: p.y, width: 14, height: 20))
                ctx.setFillColor(UIColor(hex: 0x8A5A30).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x + 3, y: p.y + 3, width: 8, height: 12))
            }
        case .boulodrome:
            for _ in 0..<30000 {
                let p = CGPoint(x: CGFloat(rng.unit()) * size.width, y: CGFloat(rng.unit()) * size.height)
                ctx.setFillColor(UIColor(hex: [0x8E6640, 0xB88A5E, 0x9A7048][rng.int(0, 2)], alpha: 0.5).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x, y: p.y, width: 2, height: 2))
            }
            // Wooden boards around the court.
            for x in [-2.55, 2.25] {
                let r = CGRect(x: px(Vec2(x, 0)).x, y: px(Vec2(0, Piste.length + 0.6)).y, width: CGFloat(0.3) * ppm,
                               height: CGFloat(Piste.length + 1.8) * ppm)
                ctx.setFillColor(UIColor(hex: 0x6E4A2A).cgColor)
                ctx.fill(r)
                ctx.setFillColor(UIColor(hex: 0x8E6440).cgColor)
                ctx.fill(r.insetBy(dx: 3, dy: 0))
            }
        }
        _ = rect
    }

    // MARK: Scenery

    static func backdrop(_ kind: TerrainKind) -> UIImage {
        if let c = backdropCache[kind] { return c }
        let size = CGSize(width: 2048, height: 512)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let img = UIGraphicsImageRenderer(size: size, format: format).image { r in
            var rng = SeededRandom(seed: SeededRandom.seed(9, UInt64(TerrainKind.allCases.firstIndex(of: kind) ?? 0)))
            drawBackdrop(r.cgContext, size: size, kind: kind, rng: &rng)
        }
        backdropCache[kind] = img
        return img
    }

    private static func drawBackdrop(_ ctx: CGContext, size: CGSize, kind: TerrainKind, rng: inout SeededRandom) {
        let w = size.width, h = size.height
        // 32 px per metre; the ground line is the bottom edge.
        let m: CGFloat = 32
        switch kind {
        case .square:
            // Distant hills, then whitewashed houses with Algarve chimneys and a bell tower.
            hills(ctx, w: w, base: h - 6 * m, height: 2.2 * m, color: UIColor(hex: 0x9DB7A8), rng: &rng)
            var x: CGFloat = -20
            while x < w {
                let hw = CGFloat(rng.range(5, 9)) * m
                let hh = CGFloat(rng.range(3.4, 5.2)) * m
                if abs(x + hw / 2 - w / 2) < 3 * m {
                    tower(ctx, x: x + hw / 2 - 1.4 * m, base: h, m: m)
                }
                house(ctx, rect: CGRect(x: x, y: h - hh, width: hw, height: hh), m: m, rng: &rng)
                x += hw + CGFloat(rng.range(0, 0.6)) * m
            }
            // Orange trees in front.
            for _ in 0..<9 {
                let cx = CGFloat(rng.range(0, Double(w)))
                tree(ctx, center: CGPoint(x: cx, y: h - 1.6 * m), radius: 1.1 * m, trunk: 1.4 * m,
                     colors: [0x2F5A26, 0x3E6E2E, 0x4C7E36], fruit: 0xF99C00, rng: &rng)
            }
        case .garden:
            hills(ctx, w: w, base: h - 5 * m, height: 2.5 * m, color: UIColor(hex: 0x9CB8C4), rng: &rng)
            // Rooftops behind the trees.
            var x: CGFloat = 0
            while x < w {
                let hw = CGFloat(rng.range(6, 10)) * m
                house(ctx, rect: CGRect(x: x, y: h - 5.5 * m, width: hw, height: 5.5 * m), m: m, rng: &rng)
                x += hw
            }
            // A bandstand.
            bandstand(ctx, center: w * 0.62, base: h, m: m)
            // Plane trees.
            for i in 0..<11 {
                let cx = CGFloat(i) * w / 10 + CGFloat(rng.range(-30, 30))
                tree(ctx, center: CGPoint(x: cx, y: h - 6 * m), radius: 3.2 * m, trunk: 5 * m,
                     colors: [0x3F6A2A, 0x4E7C34, 0x5E8E3E, 0x6E9E48], fruit: nil, rng: &rng, mottled: true)
            }
            // Benches and lamp posts.
            for i in 0..<6 {
                let cx = CGFloat(i) * w / 5 + 40
                bench(ctx, x: cx, base: h, m: m)
                lamp(ctx, x: cx + 3.5 * m, base: h, m: m)
            }
        case .beach:
            // The sea to the horizon, the low sun, golden cliffs at the sides.
            let horizon = h - 1.1 * m
            let sea = [UIColor(hex: 0x3A4A7A).cgColor, UIColor(hex: 0x7A6A86).cgColor, UIColor(hex: 0xE89A6A).cgColor] as CFArray
            let seaG = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: sea, locations: [0, 0.55, 1])!
            ctx.saveGState()
            ctx.addRect(CGRect(x: 0, y: horizon, width: w, height: h - horizon))
            ctx.clip()
            ctx.drawLinearGradient(seaG, start: CGPoint(x: 0, y: horizon), end: CGPoint(x: 0, y: h), options: [])
            // Sun path on the water.
            for k in 0..<26 {
                let y = horizon + CGFloat(k) * 1.4
                let half = CGFloat(10 + k * 6) * CGFloat(rng.range(0.6, 1.2))
                ctx.setFillColor(UIColor(hex: 0xFFC27A, alpha: 0.55).cgColor)
                ctx.fill(CGRect(x: w * 0.47 - half, y: y, width: half * 2, height: 0.9))
            }
            ctx.restoreGState()
            cliffs(ctx, fromX: 0, toX: w * 0.3, base: h, m: m, rng: &rng)
            cliffs(ctx, fromX: w * 0.72, toX: w, base: h, m: m, rng: &rng)
            // A fishing boat.
            boat(ctx, x: w * 0.58, y: horizon + 0.2 * m, m: m)
            // Beach umbrellas.
            for i in 0..<5 {
                umbrella(ctx, x: w * 0.33 + CGFloat(i) * 2.6 * m, base: h, m: m, color: [0xF99C00, 0x2B7BB9, 0xE2E8F0][i % 3])
            }
        case .pines:
            hills(ctx, w: w, base: h - 4 * m, height: 3 * m, color: UIColor(hex: 0x9DB0A0), rng: &rng)
            hills(ctx, w: w, base: h - 2.4 * m, height: 2 * m, color: UIColor(hex: 0x7E9682), rng: &rng)
            // Umbrella pines: tall bare trunks, flat crowns.
            for _ in 0..<16 {
                let cx = CGFloat(rng.range(-40, Double(w) + 40))
                let height = CGFloat(rng.range(7, 11)) * m
                umbrellaPine(ctx, x: cx, base: h, height: height, m: m, rng: &rng)
            }
        case .boulodrome:
            hills(ctx, w: w, base: h - 5 * m, height: 2.8 * m, color: UIColor(hex: 0xB7A6B8), rng: &rng)
            // Lavender rows.
            for row in 0..<3 {
                let y = h - CGFloat(4.4 - Double(row) * 0.5) * m
                for i in 0..<70 {
                    let cx = CGFloat(i) * w / 69
                    ctx.setFillColor(UIColor(hex: [0x7C68B8, 0x8E78C8, 0x6A58A6][(i + row) % 3]).cgColor)
                    ctx.fillEllipse(in: CGRect(x: cx - 0.6 * m, y: y - 0.3 * m, width: 1.2 * m, height: 0.6 * m))
                }
            }
            // The café.
            cafe(ctx, center: w * 0.4, base: h, m: m)
            for i in 0..<9 {
                let cx = CGFloat(i) * w / 8 + CGFloat(rng.range(-20, 20))
                tree(ctx, center: CGPoint(x: cx, y: h - 6.5 * m), radius: 3 * m, trunk: 5.5 * m,
                     colors: [0x4E6E2E, 0x5E7E38, 0x6E8E44, 0x7E9A50], fruit: nil, rng: &rng, mottled: true)
            }
            for i in 0..<10 {
                chair(ctx, x: w * 0.3 + CGFloat(i) * 1.6 * m, base: h, m: m)
            }
        }
    }

    private static func hills(_ ctx: CGContext, w: CGFloat, base: CGFloat, height: CGFloat, color: UIColor, rng: inout SeededRandom) {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: base + height * 2))
        var x: CGFloat = 0
        path.addLine(to: CGPoint(x: 0, y: base))
        while x < w {
            let nx = x + CGFloat(rng.range(140, 320))
            path.addQuadCurve(to: CGPoint(x: nx, y: base + CGFloat(rng.range(-0.2, 0.4)) * height),
                              controlPoint: CGPoint(x: (x + nx) / 2, y: base - height * CGFloat(rng.range(0.4, 1))))
            x = nx
        }
        path.addLine(to: CGPoint(x: w, y: base + height * 2))
        path.close()
        ctx.setFillColor(color.cgColor)
        ctx.addPath(path.cgPath)
        ctx.fillPath()
    }

    private static func house(_ ctx: CGContext, rect: CGRect, m: CGFloat, rng: inout SeededRandom) {
        let wall = UIColor(hex: [0xF7F4EE, 0xFBF8F2, 0xF1ECE2][rng.int(0, 2)])
        ctx.setFillColor(wall.cgColor)
        ctx.fill(rect)
        // Coloured band at the base, typical of the Algarve.
        let trim = UIColor(hex: [0x2F6DB5, 0xE0A030, 0x3D8C6A, 0xC0503A][rng.int(0, 3)])
        ctx.setFillColor(trim.cgColor)
        ctx.fill(CGRect(x: rect.minX, y: rect.maxY - 0.5 * m, width: rect.width, height: 0.5 * m))
        ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 0.18 * m))
        // Windows and a door.
        let cols = max(2, Int(rect.width / (1.9 * m)))
        for i in 0..<cols {
            let wx = rect.minX + (CGFloat(i) + 0.5) * rect.width / CGFloat(cols) - 0.4 * m
            let wy = rect.minY + 0.9 * m
            ctx.setFillColor(trim.withAlphaComponent(0.9).cgColor)
            ctx.fill(CGRect(x: wx - 0.12 * m, y: wy - 0.12 * m, width: 1.04 * m, height: 1.34 * m))
            ctx.setFillColor(UIColor(hex: 0x2A3440).cgColor)
            ctx.fill(CGRect(x: wx, y: wy, width: 0.8 * m, height: 1.1 * m))
            if i == cols / 2 && rect.height > 3.6 * m {
                ctx.setFillColor(UIColor(hex: 0x6A3E20).cgColor)
                ctx.fill(CGRect(x: wx, y: rect.maxY - 2.3 * m, width: 0.9 * m, height: 1.8 * m))
            }
        }
        // A terracotta roof edge or a flat terrace, and an Algarve chimney.
        if rng.chance(0.6) {
            let roof = UIBezierPath()
            roof.move(to: CGPoint(x: rect.minX - 0.2 * m, y: rect.minY))
            roof.addLine(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.minY - 1.1 * m))
            roof.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.12, y: rect.minY - 1.1 * m))
            roof.addLine(to: CGPoint(x: rect.maxX + 0.2 * m, y: rect.minY))
            roof.close()
            ctx.setFillColor(UIColor(hex: 0xB8562E).cgColor)
            ctx.addPath(roof.cgPath)
            ctx.fillPath()
            ctx.setStrokeColor(UIColor(hex: 0x8E3E1E, alpha: 0.6).cgColor)
            ctx.setLineWidth(1)
            var lx = rect.minX
            while lx < rect.maxX {
                ctx.move(to: CGPoint(x: lx, y: rect.minY))
                ctx.addLine(to: CGPoint(x: lx + 0.1 * m, y: rect.minY - 1.05 * m))
                lx += 0.35 * m
            }
            ctx.strokePath()
        }
        if rng.chance(0.75) {
            chimney(ctx, x: rect.minX + rect.width * CGFloat(rng.range(0.2, 0.8)), top: rect.minY - 0.4 * m, m: m)
        }
    }

    /// The lacework chimney of the Algarve.
    private static func chimney(_ ctx: CGContext, x: CGFloat, top: CGFloat, m: CGFloat) {
        let body = CGRect(x: x - 0.4 * m, y: top - 1.6 * m, width: 0.8 * m, height: 1.6 * m)
        ctx.setFillColor(UIColor(hex: 0xFFFFFF).cgColor)
        ctx.fill(body)
        // Lattice openings.
        ctx.setFillColor(UIColor(hex: 0x3A3A44).cgColor)
        for row in 0..<3 {
            for col in 0..<2 {
                let d = UIBezierPath()
                let cx = body.minX + (CGFloat(col) + 0.5) * body.width / 2
                let cy = body.minY + 0.3 * m + CGFloat(row) * 0.38 * m
                d.move(to: CGPoint(x: cx, y: cy - 0.12 * m))
                d.addLine(to: CGPoint(x: cx + 0.1 * m, y: cy))
                d.addLine(to: CGPoint(x: cx, y: cy + 0.12 * m))
                d.addLine(to: CGPoint(x: cx - 0.1 * m, y: cy))
                d.close()
                ctx.addPath(d.cgPath)
                ctx.fillPath()
            }
        }
        // Little cap.
        let cap = UIBezierPath()
        cap.move(to: CGPoint(x: body.minX - 0.12 * m, y: body.minY))
        cap.addLine(to: CGPoint(x: x, y: body.minY - 0.5 * m))
        cap.addLine(to: CGPoint(x: body.maxX + 0.12 * m, y: body.minY))
        cap.close()
        ctx.setFillColor(UIColor(hex: 0xF4F0E8).cgColor)
        ctx.addPath(cap.cgPath)
        ctx.fillPath()
        ctx.setFillColor(UIColor(hex: 0xF99C00).cgColor)
        ctx.fill(CGRect(x: x - 0.04 * m, y: body.minY - 0.75 * m, width: 0.08 * m, height: 0.3 * m))
    }

    private static func tower(_ ctx: CGContext, x: CGFloat, base: CGFloat, m: CGFloat) {
        let body = CGRect(x: x, y: base - 10 * m, width: 2.8 * m, height: 10 * m)
        ctx.setFillColor(UIColor(hex: 0xFAF7F0).cgColor)
        ctx.fill(body)
        ctx.setFillColor(UIColor(hex: 0xE3C88C).cgColor)
        ctx.fill(CGRect(x: body.minX, y: body.minY, width: body.width, height: 0.3 * m))
        ctx.setFillColor(UIColor(hex: 0x3A3A44).cgColor)
        ctx.addPath(UIBezierPath(roundedRect: CGRect(x: body.midX - 0.6 * m, y: body.minY + 0.8 * m, width: 1.2 * m, height: 1.8 * m),
                                 byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: 0.6 * m, height: 0.6 * m)).cgPath)
        ctx.fillPath()
        ctx.setFillColor(UIColor(hex: 0xC9A24A).cgColor)
        ctx.fillEllipse(in: CGRect(x: body.midX - 0.35 * m, y: body.minY + 1.6 * m, width: 0.7 * m, height: 0.7 * m))
        let roof = UIBezierPath()
        roof.move(to: CGPoint(x: body.minX - 0.2 * m, y: body.minY))
        roof.addLine(to: CGPoint(x: body.midX, y: body.minY - 2 * m))
        roof.addLine(to: CGPoint(x: body.maxX + 0.2 * m, y: body.minY))
        roof.close()
        ctx.setFillColor(UIColor(hex: 0xB8562E).cgColor)
        ctx.addPath(roof.cgPath)
        ctx.fillPath()
    }

    private static func tree(_ ctx: CGContext, center: CGPoint, radius: CGFloat, trunk: CGFloat, colors: [UInt32],
                             fruit: UInt32?, rng: inout SeededRandom, mottled: Bool = false) {
        ctx.setFillColor(UIColor(hex: mottled ? 0xA8A090 : 0x5A3E24).cgColor)
        ctx.fill(CGRect(x: center.x - radius * 0.1, y: center.y, width: radius * 0.2, height: trunk))
        if mottled {
            for _ in 0..<6 {
                ctx.setFillColor(UIColor(hex: 0xD8D0BC, alpha: 0.7).cgColor)
                ctx.fillEllipse(in: CGRect(x: center.x - radius * 0.08, y: center.y + CGFloat(rng.unit()) * trunk, width: radius * 0.12, height: radius * 0.2))
            }
        }
        for k in 0..<colors.count * 5 {
            let col = colors[k % colors.count]
            let a = rng.range(0, 2 * .pi)
            let d = CGFloat(rng.range(0, 0.6)) * radius
            let rr = radius * CGFloat(rng.range(0.4, 0.7))
            let c = CGPoint(x: center.x + cos(a) * d, y: center.y - radius * 0.2 + sin(a) * d * 0.7)
            ctx.setFillColor(UIColor(hex: col).cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2))
        }
        if let fruit {
            for _ in 0..<10 {
                let a = rng.range(0, 2 * .pi)
                let d = CGFloat(rng.range(0.2, 0.75)) * radius
                ctx.setFillColor(UIColor(hex: fruit).cgColor)
                let s = radius * 0.14
                ctx.fillEllipse(in: CGRect(x: center.x + cos(a) * d - s / 2, y: center.y - radius * 0.2 + sin(a) * d * 0.7 - s / 2, width: s, height: s))
            }
        }
    }

    private static func umbrellaPine(_ ctx: CGContext, x: CGFloat, base: CGFloat, height: CGFloat, m: CGFloat, rng: inout SeededRandom) {
        let lean = CGFloat(rng.range(-0.8, 0.8)) * m
        ctx.setStrokeColor(UIColor(hex: 0x5A3E2A).cgColor)
        ctx.setLineWidth(0.45 * m)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: x, y: base))
        ctx.addQuadCurve(to: CGPoint(x: x + lean, y: base - height), control: CGPoint(x: x - lean * 0.5, y: base - height * 0.5))
        ctx.strokePath()
        let crownW = CGFloat(rng.range(5, 8)) * m
        for k in 0..<14 {
            let cx = x + lean + CGFloat(rng.range(-0.5, 0.5)) * crownW
            let cy = base - height - CGFloat(rng.range(-0.4, 1.0)) * m
            let rw = CGFloat(rng.range(1.4, 2.6)) * m
            ctx.setFillColor(UIColor(hex: [0x2E4A26, 0x3A5A2E, 0x456A36][k % 3]).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - rw, y: cy - rw * 0.45, width: rw * 2, height: rw * 0.9))
        }
    }

    private static func cliffs(_ ctx: CGContext, fromX: CGFloat, toX: CGFloat, base: CGFloat, m: CGFloat, rng: inout SeededRandom) {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: fromX, y: base))
        var x = fromX
        let rising = fromX < 10
        while x < toX {
            let nx = min(toX, x + CGFloat(rng.range(30, 70)))
            let t = (nx - fromX) / (toX - fromX)
            let height = (rising ? (1 - t) : t) * 7 * m + 1.5 * m
            path.addLine(to: CGPoint(x: x, y: base - height - CGFloat(rng.range(0, 0.6)) * m))
            path.addLine(to: CGPoint(x: nx, y: base - height))
            x = nx
        }
        path.addLine(to: CGPoint(x: toX, y: base))
        path.close()
        ctx.setFillColor(UIColor(hex: 0xC97A3E).cgColor)
        ctx.addPath(path.cgPath)
        ctx.fillPath()
        // Strata.
        ctx.saveGState()
        ctx.addPath(path.cgPath)
        ctx.clip()
        for k in 0..<12 {
            ctx.setFillColor(UIColor(hex: k % 2 == 0 ? 0xE09A54 : 0xA85E2C, alpha: 0.45).cgColor)
            ctx.fill(CGRect(x: fromX, y: base - CGFloat(k) * 0.7 * m, width: toX - fromX, height: 0.25 * m))
        }
        ctx.setFillColor(UIColor(hex: 0x5E7A3A).cgColor)
        ctx.fill(CGRect(x: fromX, y: 0, width: toX - fromX, height: base - 8.3 * m))
        ctx.restoreGState()
    }

    private static func boat(_ ctx: CGContext, x: CGFloat, y: CGFloat, m: CGFloat) {
        let hull = UIBezierPath()
        hull.move(to: CGPoint(x: x - 1.2 * m, y: y - 0.3 * m))
        hull.addLine(to: CGPoint(x: x + 1.2 * m, y: y - 0.3 * m))
        hull.addLine(to: CGPoint(x: x + 0.9 * m, y: y))
        hull.addLine(to: CGPoint(x: x - 0.9 * m, y: y))
        hull.close()
        ctx.setFillColor(UIColor(hex: 0x2A2A40).cgColor)
        ctx.addPath(hull.cgPath)
        ctx.fillPath()
        ctx.fill(CGRect(x: x - 0.03 * m, y: y - 1.6 * m, width: 0.06 * m, height: 1.3 * m))
    }

    private static func umbrella(_ ctx: CGContext, x: CGFloat, base: CGFloat, m: CGFloat, color: UInt32) {
        ctx.setFillColor(UIColor(hex: 0xE8E0D0).cgColor)
        ctx.fill(CGRect(x: x - 0.04 * m, y: base - 2.4 * m, width: 0.08 * m, height: 2.4 * m))
        let top = UIBezierPath()
        top.move(to: CGPoint(x: x - 1.1 * m, y: base - 2.1 * m))
        top.addQuadCurve(to: CGPoint(x: x + 1.1 * m, y: base - 2.1 * m), controlPoint: CGPoint(x: x, y: base - 3.3 * m))
        top.close()
        ctx.setFillColor(UIColor(hex: color).cgColor)
        ctx.addPath(top.cgPath)
        ctx.fillPath()
    }

    private static func bandstand(_ ctx: CGContext, center: CGFloat, base: CGFloat, m: CGFloat) {
        ctx.setFillColor(UIColor(hex: 0xEDE6D8).cgColor)
        ctx.fill(CGRect(x: center - 2.5 * m, y: base - 1 * m, width: 5 * m, height: 1 * m))
        ctx.setFillColor(UIColor(hex: 0x3E5A46).cgColor)
        for k in 0..<6 {
            ctx.fill(CGRect(x: center - 2.3 * m + CGFloat(k) * 0.9 * m, y: base - 3.6 * m, width: 0.12 * m, height: 2.6 * m))
        }
        let roof = UIBezierPath()
        roof.move(to: CGPoint(x: center - 2.8 * m, y: base - 3.6 * m))
        roof.addQuadCurve(to: CGPoint(x: center + 2.8 * m, y: base - 3.6 * m), controlPoint: CGPoint(x: center, y: base - 5.6 * m))
        roof.close()
        ctx.addPath(roof.cgPath)
        ctx.fillPath()
    }

    private static func bench(_ ctx: CGContext, x: CGFloat, base: CGFloat, m: CGFloat) {
        ctx.setFillColor(UIColor(hex: 0x2E4A36).cgColor)
        ctx.fill(CGRect(x: x, y: base - 0.5 * m, width: 0.08 * m, height: 0.5 * m))
        ctx.fill(CGRect(x: x + 1.7 * m, y: base - 0.5 * m, width: 0.08 * m, height: 0.5 * m))
        ctx.setFillColor(UIColor(hex: 0x8A5A30).cgColor)
        ctx.fill(CGRect(x: x - 0.1 * m, y: base - 0.55 * m, width: 2 * m, height: 0.14 * m))
        ctx.fill(CGRect(x: x - 0.1 * m, y: base - 1.0 * m, width: 2 * m, height: 0.14 * m))
    }

    private static func lamp(_ ctx: CGContext, x: CGFloat, base: CGFloat, m: CGFloat) {
        ctx.setFillColor(UIColor(hex: 0x23302A).cgColor)
        ctx.fill(CGRect(x: x - 0.05 * m, y: base - 3.4 * m, width: 0.1 * m, height: 3.4 * m))
        ctx.fill(CGRect(x: x - 0.25 * m, y: base - 3.9 * m, width: 0.5 * m, height: 0.5 * m))
        ctx.setFillColor(UIColor(hex: 0xFFE8A8).cgColor)
        ctx.fill(CGRect(x: x - 0.17 * m, y: base - 3.82 * m, width: 0.34 * m, height: 0.34 * m))
    }

    private static func cafe(_ ctx: CGContext, center: CGFloat, base: CGFloat, m: CGFloat) {
        let body = CGRect(x: center - 6 * m, y: base - 5 * m, width: 12 * m, height: 5 * m)
        ctx.setFillColor(UIColor(hex: 0xEADBC0).cgColor)
        ctx.fill(body)
        ctx.setFillColor(UIColor(hex: 0x6E8E9E).cgColor)
        for k in 0..<5 {
            ctx.fill(CGRect(x: body.minX + 0.8 * m + CGFloat(k) * 2.3 * m, y: body.minY + 0.8 * m, width: 1.2 * m, height: 1.6 * m))
        }
        // Striped awning.
        for k in 0..<16 {
            ctx.setFillColor(UIColor(hex: k % 2 == 0 ? 0xC0503A : 0xF4EEE2).cgColor)
            ctx.fill(CGRect(x: body.minX + CGFloat(k) * 0.75 * m, y: body.minY + 2.6 * m, width: 0.75 * m, height: 0.7 * m))
        }
        let roof = UIBezierPath()
        roof.move(to: CGPoint(x: body.minX - 0.3 * m, y: body.minY))
        roof.addLine(to: CGPoint(x: body.minX + 1 * m, y: body.minY - 1.4 * m))
        roof.addLine(to: CGPoint(x: body.maxX - 1 * m, y: body.minY - 1.4 * m))
        roof.addLine(to: CGPoint(x: body.maxX + 0.3 * m, y: body.minY))
        roof.close()
        ctx.setFillColor(UIColor(hex: 0xB8562E).cgColor)
        ctx.addPath(roof.cgPath)
        ctx.fillPath()
    }

    private static func chair(_ ctx: CGContext, x: CGFloat, base: CGFloat, m: CGFloat) {
        ctx.setStrokeColor(UIColor(hex: 0x2E2E36).cgColor)
        ctx.setLineWidth(0.08 * m)
        ctx.move(to: CGPoint(x: x, y: base))
        ctx.addLine(to: CGPoint(x: x, y: base - 1.2 * m))
        ctx.move(to: CGPoint(x: x, y: base - 0.55 * m))
        ctx.addLine(to: CGPoint(x: x + 0.6 * m, y: base - 0.55 * m))
        ctx.addLine(to: CGPoint(x: x + 0.6 * m, y: base))
        ctx.strokePath()
    }
}

extension TerrainKind {
    var nameKey: L10n.Key {
        switch self {
        case .square: return .square
        case .garden: return .garden
        case .beach: return .beach
        case .pines: return .pines
        case .boulodrome: return .boulodrome
        }
    }

    var noteKey: L10n.Key {
        switch self {
        case .square: return .squareNote
        case .garden: return .gardenNote
        case .beach: return .beachNote
        case .pines: return .pinesNote
        case .boulodrome: return .boulodromeNote
        }
    }

    var timeKey: L10n.Key {
        switch timeOfDay {
        case .morning: return .morning
        case .afternoon: return .afternoon
        case .dusk: return .dusk
        }
    }
}

/// A painted postcard of a terrain, for cards and the carousel.
struct TerrainPostcard: View {
    let kind: TerrainKind
    var parallax: CGFloat = 0

    var body: some View {
        let look = TerrainLook.of(kind)
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let horizon = h * 0.52
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(hex: look.skyTop), Color(hex: look.skyHorizon)], startPoint: .top, endPoint: .init(x: 0.5, y: 0.52))
                if kind == .beach || kind == .boulodrome {
                    Circle()
                        .fill(RadialGradient(colors: [Color(hex: look.sunColor), Color(hex: look.sunColor, opacity: 0)], center: .center, startRadius: 2, endRadius: h * 0.22))
                        .frame(width: h * 0.44, height: h * 0.44)
                        .position(x: w * (kind == .beach ? 0.47 : 0.2) + parallax * 0.2, y: horizon - h * 0.06)
                }
                Image(uiImage: TerrainArt.backdrop(kind))
                    .resizable()
                    .interpolation(.medium)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: w * 2.6, height: w * 2.6 / 4)
                    .position(x: w / 2 + parallax * 0.35, y: horizon - w * 2.6 / 8)
                    .allowsHitTesting(false)
                // The ground in perspective.
                Path { p in
                    p.move(to: CGPoint(x: 0, y: horizon))
                    p.addLine(to: CGPoint(x: w, y: horizon))
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.addLine(to: CGPoint(x: 0, y: h))
                }
                .fill(LinearGradient(colors: [Color(hex: look.surround).opacity(0.95), Color(hex: look.surround)], startPoint: .top, endPoint: .bottom))
                Path { p in
                    p.move(to: CGPoint(x: w * 0.42 + parallax * 0.6, y: horizon))
                    p.addLine(to: CGPoint(x: w * 0.58 + parallax * 0.6, y: horizon))
                    p.addLine(to: CGPoint(x: w * 1.05 + parallax, y: h))
                    p.addLine(to: CGPoint(x: -w * 0.05 + parallax, y: h))
                }
                .fill(LinearGradient(colors: [Color(hex: look.groundDark), Color(hex: look.ground), Color(hex: look.groundLight)],
                                     startPoint: .top, endPoint: .bottom))
                // Boules on the ground.
                JackIcon(size: max(6, h * 0.04))
                    .position(x: w * 0.5 + parallax * 0.65, y: horizon + h * 0.1)
                BouleIcon(set: .single, size: max(10, h * 0.08))
                    .position(x: w * 0.44 + parallax * 0.7, y: horizon + h * 0.16)
                BouleIcon(set: .blued, size: max(11, h * 0.09))
                    .position(x: w * 0.6 + parallax * 0.75, y: horizon + h * 0.22)
                LinearGradient(colors: [Color(hex: look.tint.0 < 1 || look.tint.2 < 0.8 ? 0xF99C00 : 0x000000, opacity: 0.12), .clear],
                               startPoint: .topTrailing, endPoint: .center)
            }
            .clipped()
        }
        // The backdrop is drawn wider and higher than the card. Clipping hides it, but it would
        // still take touches meant for the views around the card, so touches stop at its edges.
        .contentShape(Rectangle())
        .accessibilityHidden(true)
    }
}
