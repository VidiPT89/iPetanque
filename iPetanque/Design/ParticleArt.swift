import SpriteKit
import UIKit

/// Small pictures and emitters for dust, sparks, leaves and birds.
@MainActor
enum ParticleArt {
    private static var cache: [String: UIImage] = [:]

    private static func cached(_ key: String, size: CGSize, draw: (CGContext, CGRect) -> Void) -> UIImage {
        if let c = cache[key] { return c }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let img = UIGraphicsImageRenderer(size: size, format: format).image { r in
            draw(r.cgContext, CGRect(origin: .zero, size: size))
        }
        cache[key] = img
        return img
    }

    static var softDot: UIImage {
        cached("dot", size: CGSize(width: 32, height: 32)) { ctx, rect in
            let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0.4).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.4, 1])!
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0,
                                   endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: rect.width / 2, options: [])
        }
    }

    static var spark: UIImage {
        cached("spark", size: CGSize(width: 24, height: 6)) { ctx, rect in
            let colors = [UIColor(white: 1, alpha: 0).cgColor, UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.7, 1])!
            ctx.addEllipse(in: rect)
            ctx.clip()
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: rect.midY), end: CGPoint(x: rect.maxX, y: rect.midY), options: [])
        }
    }

    static func image(for ambient: TerrainLook.Ambient) -> UIImage {
        switch ambient {
        case .dust, .sand:
            return softDot
        case .leaves:
            return leaf(0x8AA840)
        case .lavender:
            return leaf(0x9A86D0)
        case .needles:
            return cached("needle", size: CGSize(width: 22, height: 6)) { ctx, rect in
                ctx.setStrokeColor(UIColor(hex: 0xB89060).cgColor)
                ctx.setLineWidth(1.6)
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: 2, y: rect.midY))
                ctx.addLine(to: CGPoint(x: rect.maxX - 2, y: rect.midY))
                ctx.strokePath()
            }
        }
    }

    private static func leaf(_ color: UInt32) -> UIImage {
        cached("leaf\(color)", size: CGSize(width: 18, height: 12)) { ctx, rect in
            let p = UIBezierPath()
            p.move(to: CGPoint(x: 1, y: rect.midY))
            p.addQuadCurve(to: CGPoint(x: rect.maxX - 1, y: rect.midY), controlPoint: CGPoint(x: rect.midX, y: 0))
            p.addQuadCurve(to: CGPoint(x: 1, y: rect.midY), controlPoint: CGPoint(x: rect.midX, y: rect.maxY))
            ctx.setFillColor(UIColor(hex: color).cgColor)
            ctx.addPath(p.cgPath)
            ctx.fillPath()
            ctx.setStrokeColor(UIColor(white: 0, alpha: 0.25).cgColor)
            ctx.setLineWidth(0.8)
            ctx.move(to: CGPoint(x: 2, y: rect.midY))
            ctx.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.midY))
            ctx.strokePath()
        }
    }

    static func bird(gull: Bool) -> UIImage {
        cached(gull ? "gull" : "bird", size: CGSize(width: 40, height: 18)) { ctx, rect in
            ctx.setStrokeColor((gull ? UIColor(white: 0.97, alpha: 1) : UIColor(white: 0.15, alpha: 1)).cgColor)
            ctx.setLineWidth(gull ? 3 : 2.4)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: 2, y: 6))
            ctx.addQuadCurve(to: CGPoint(x: rect.midX, y: 12), control: CGPoint(x: 12, y: 0))
            ctx.addQuadCurve(to: CGPoint(x: rect.maxX - 2, y: 6), control: CGPoint(x: rect.maxX - 12, y: 0))
            ctx.strokePath()
        }
    }

    /// Dust thrown up where a boule lands; sand on the beach, grit on gravel.
    static func dust(look: TerrainLook, terrain: TerrainKind, strength: Double, scale: CGFloat) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = SKTexture(image: softDot)
        let s = clamp(strength / 6, 0.15, 1)
        let count = terrain == .beach ? 46 : terrain == .garden ? 30 : 34
        e.numParticlesToEmit = Int(Double(count) * (0.4 + s))
        e.particleBirthRate = 600
        e.particleLifetime = terrain == .beach ? 0.9 : 1.3
        e.particleLifetimeRange = 0.5
        e.particleColor = UIColor(hex: terrain == .garden ? 0xD8CDB8 : look.groundLight)
        e.particleColorBlendFactor = 1
        e.particleAlpha = 0.7
        e.particleAlphaSpeed = -0.6
        e.particleScale = 0.35 * scale
        e.particleScaleRange = 0.2 * scale
        e.particleScaleSpeed = (terrain == .beach ? 0.1 : 0.45) * scale
        e.particleSpeed = CGFloat(40 + 110 * s) * scale
        e.particleSpeedRange = 40 * scale
        e.emissionAngle = .pi / 2
        e.emissionAngleRange = .pi * 0.9
        e.yAcceleration = (terrain == .beach ? -260 : -60) * scale
        e.particlePositionRange = CGVector(dx: 6 * scale, dy: 2 * scale)
        return e
    }

    /// A short burst of sparks when steel meets steel.
    static func sparks(strength: Double, scale: CGFloat) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = SKTexture(image: spark)
        let s = clamp(strength / 3, 0.2, 1)
        e.numParticlesToEmit = Int(10 + 26 * s)
        e.particleBirthRate = 900
        e.particleLifetime = 0.28
        e.particleLifetimeRange = 0.12
        e.particleColor = UIColor(hex: 0xFFE8A0)
        e.particleColorBlendFactor = 1
        e.particleBlendMode = .add
        e.particleAlphaSpeed = -3
        e.particleScale = 0.5 * scale
        e.particleScaleRange = 0.2 * scale
        e.particleSpeed = CGFloat(120 + 220 * s) * max(scale, 0.6)
        e.particleSpeedRange = 80
        e.emissionAngleRange = .pi * 2
        e.particleRotationRange = 0
        e.yAcceleration = -400
        return e
    }
}
