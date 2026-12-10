import Foundation

/// The playing area, in metres. The circle sits near y = 1 and the game is played towards +y.
enum Piste {
    static let halfWidth = 2.0
    static let length = 15.0
    static let back = -1.0
    static let circleY = 1.0
    static let circleRadius = 0.25
    /// The jack must land between these distances from the circle.
    static let jackMin = 6.0
    static let jackMax = 10.0
    /// And this far from the side and end ropes.
    static let jackEdgeMargin = 0.5

    static func isInside(_ p: Vec2) -> Bool {
        abs(p.x) <= halfWidth && p.y <= length && p.y >= back
    }
}

enum TimeOfDay: String, Codable, Sendable {
    case morning, afternoon, dusk
}

/// The five terrains. Each has its own ground, behaviour, light and sound.
enum TerrainKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case square, garden, beach, pines, boulodrome

    var id: String { rawValue }

    var spec: TerrainSpec {
        switch self {
        case .square:
            return TerrainSpec(rollDecel: 1.05, restitution: 0.22, landingDrag: 0.55, scatter: 0.035,
                               features: 14, featureHeight: 0.0055, featureSize: 0.10...0.26)
        case .garden:
            return TerrainSpec(rollDecel: 1.85, restitution: 0.32, landingDrag: 0.5, scatter: 0.14,
                               features: 24, featureHeight: 0.0045, featureSize: 0.05...0.14)
        case .beach:
            return TerrainSpec(rollDecel: 3.1, restitution: 0.05, landingDrag: 0.85, scatter: 0.02,
                               features: 8, featureHeight: 0.004, featureSize: 0.18...0.36)
        case .pines:
            return TerrainSpec(rollDecel: 0.78, restitution: 0.18, landingDrag: 0.5, scatter: 0.06,
                               features: 20, featureHeight: 0.0085, featureSize: 0.08...0.22)
        case .boulodrome:
            return TerrainSpec(rollDecel: 0.88, restitution: 0.2, landingDrag: 0.45, scatter: 0.012,
                               features: 6, featureHeight: 0.0028, featureSize: 0.15...0.3)
        }
    }

    var timeOfDay: TimeOfDay {
        switch self {
        case .square, .pines: return .morning
        case .garden: return .afternoon
        case .beach, .boulodrome: return .dusk
        }
    }
}

/// How a ground behaves under a steel boule.
struct TerrainSpec: Equatable, Sendable {
    /// Rolling deceleration, m/s².
    var rollDecel: Double
    /// Share of the vertical speed kept on a bounce.
    var restitution: Double
    /// How much horizontal speed a hard landing takes away.
    var landingDrag: Double
    /// Random deviation on landing, in radians at a hard landing.
    var scatter: Double
    /// Stones, hollows and roots on the ground.
    var features: Int
    var featureHeight: Double
    var featureSize: ClosedRange<Double>
}

/// A stone, a hollow or a root: a small bump in the ground that nudges a rolling boule.
struct GroundFeature: Codable, Equatable, Sendable {
    var center: Vec2
    /// Spread, metres.
    var size: Double
    /// Height in metres; negative is a hollow.
    var height: Double
    /// Stretch along x (roots are long and thin).
    var stretch: Double
}

/// The ground of one match: the terrain and its seeded irregularities.
struct TerrainField: Codable, Equatable, Sendable {
    var kind: TerrainKind
    var seed: UInt64
    var features: [GroundFeature]

    init(kind: TerrainKind, seed: UInt64) {
        self.kind = kind
        self.seed = seed
        var rng = SeededRandom(seed: SeededRandom.seed(seed, UInt64(TerrainKind.allCases.firstIndex(of: kind)! + 1)))
        let spec = kind.spec
        var list: [GroundFeature] = []
        for _ in 0..<spec.features {
            let c = Vec2(rng.range(-Piste.halfWidth + 0.2, Piste.halfWidth - 0.2), rng.range(3.0, Piste.length - 1.0))
            let size = rng.range(spec.featureSize.lowerBound, spec.featureSize.upperBound)
            let hollow = rng.chance(kind == .beach ? 0.6 : 0.4)
            let h = spec.featureHeight * rng.range(0.5, 1.0) * (hollow ? -1 : 1)
            let stretch = kind == .pines && !hollow ? rng.range(2.0, 4.5) : 1
            list.append(GroundFeature(center: c, size: size, height: h, stretch: stretch))
        }
        features = list
    }

    /// The ground height at a point (only for the gentle slopes; the ground is otherwise flat).
    func height(at p: Vec2) -> Double {
        var h = 0.0
        for f in features {
            let dx = (p.x - f.center.x) / f.stretch
            let dy = p.y - f.center.y
            let s2 = f.size * f.size
            let d2 = dx * dx + dy * dy
            if d2 > 9 * s2 { continue }
            h += f.height * exp(-d2 / (2 * s2))
        }
        return h
    }

    /// The slope (gradient of the height), dimensionless.
    func slope(at p: Vec2) -> Vec2 {
        var g = Vec2.zero
        for f in features {
            let dx = (p.x - f.center.x) / f.stretch
            let dy = p.y - f.center.y
            let s2 = f.size * f.size
            let d2 = dx * dx + dy * dy
            if d2 > 9 * s2 { continue }
            let e = f.height * exp(-d2 / (2 * s2))
            g += Vec2(-e * dx / (s2 * f.stretch), -e * dy / s2)
        }
        return g
    }
}
