import Foundation

/// The four throws.
enum ThrowStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Roulette: leaves low and rolls nearly all the way.
    case roll
    /// Demi-portée: a middle arc, lands halfway and rolls the rest.
    case halfLob
    /// Portée: a high arc, lands near the target and barely rolls.
    case highLob
    /// Tir: a tight throw to strike a boule out of its place.
    case shot

    var id: String { rawValue }

    /// Launch angle above the horizontal, radians.
    var elevation: Double {
        switch self {
        case .roll: return 5 * .pi / 180
        case .halfLob: return 30 * .pi / 180
        case .highLob: return 56 * .pi / 180
        case .shot: return 9 * .pi / 180
        }
    }

    /// Height of the hand at release: crouched to point, standing to shoot.
    var releaseHeight: Double {
        switch self {
        case .roll: return 0.32
        case .halfLob: return 0.5
        case .highLob: return 0.7
        case .shot: return 1.0
        }
    }

    /// Where the first landing can be, measured from the release point.
    var reach: ClosedRange<Double> {
        switch self {
        case .roll: return 0.6...4.0
        case .halfLob: return 1.5...9.5
        case .highLob: return 2.0...10.5
        case .shot: return 3.0...11.5
        }
    }

    /// The backspin a good player puts on this throw without thinking about it.
    var naturalBackspin: Double {
        switch self {
        case .roll: return 0
        case .halfLob: return 0.1
        case .highLob: return 0.25
        case .shot: return 0
        }
    }
}

/// One throw, as chosen by a player or the rival.
struct ThrowInput: Codable, Equatable, Sendable {
    var style: ThrowStyle
    /// Direction, radians from +y towards +x.
    var heading: Double
    /// Distance from the release point to the first landing, metres.
    var distance: Double
    /// Side spin, -1 (curves left) to 1 (curves right).
    var sideSpin: Double = 0
    /// Extra backspin, 0 to 1.
    var backSpin: Double = 0
}

enum Launch {
    /// Where the boule leaves the hand.
    static func releasePoint(circle: Vec2, style: ThrowStyle, heading: Double) -> Vec3 {
        Vec3(circle + Vec2.heading(heading) * 0.3, z: style.releaseHeight)
    }

    /// The launch velocity that makes the boule's centre come down at `radius` height
    /// after `distance` metres.
    static func velocity(style: ThrowStyle, distance: Double, heading: Double, radius: Double) -> Vec3 {
        let theta = style.elevation
        let h = style.releaseHeight - radius
        let d = max(distance, 0.05)
        let c = cos(theta)
        let denom = 2 * c * c * (h + d * tan(theta))
        let speed = (World.gravity * d * d / max(denom, 1e-6)).squareRoot()
        let dir = Vec2.heading(heading)
        return Vec3(dir * (speed * c), z: speed * sin(theta))
    }

    /// The first landing point on the ground.
    static func landingPoint(circle: Vec2, input: ThrowInput) -> Vec2 {
        releasePoint(circle: circle, style: input.style, heading: input.heading).ground
            + Vec2.heading(input.heading) * input.distance
    }

    /// Points along the flight, for the thin height arc while aiming.
    static func arc(circle: Vec2, input: ThrowInput, radius: Double, samples: Int = 24) -> [Vec3] {
        let start = releasePoint(circle: circle, style: input.style, heading: input.heading)
        let v = velocity(style: input.style, distance: input.distance, heading: input.heading, radius: radius)
        let horizontal = v.ground.length
        guard horizontal > 1e-6 else { return [start] }
        let total = input.distance / horizontal
        return (0...samples).map { i in
            let t = total * Double(i) / Double(samples)
            return Vec3(start.x + v.x * t, start.y + v.y * t, start.z + v.z * t - 0.5 * World.gravity * t * t)
        }
    }

    /// Distance and heading to make the first landing at a ground point.
    static func aim(at target: Vec2, from circle: Vec2, style: ThrowStyle) -> (heading: Double, distance: Double) {
        // The release point moves with the heading; two passes settle it.
        var heading = (target - circle).heading
        for _ in 0..<2 {
            let release = releasePoint(circle: circle, style: style, heading: heading).ground
            heading = (target - release).heading
        }
        let release = releasePoint(circle: circle, style: style, heading: heading).ground
        return (heading, target.distance(to: release))
    }
}
