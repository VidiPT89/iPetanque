import Foundation

/// The three training workshops, scored in stars.
enum Workshop: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Stop inside the rings around the jack.
    case pointing
    /// Knock the marked boule away.
    case shooting
    /// Strike it dead on and take its place.
    case carreau

    var id: String { rawValue }

    var throwsPerRound: Int {
        switch self {
        case .pointing: return 6
        case .shooting, .carreau: return 5
        }
    }

    var maxPoints: Int {
        switch self {
        case .pointing: return 18
        case .shooting: return 5
        case .carreau: return 10
        }
    }

    var suggestedStyle: ThrowStyle {
        self == .pointing ? .halfLob : .shot
    }

    var terrain: TerrainKind {
        switch self {
        case .pointing: return .square
        case .shooting: return .boulodrome
        case .carreau: return .boulodrome
        }
    }

    /// The situation for one throw.
    func setup(throwIndex: Int) -> (jack: Vec2, target: Vec2?) {
        switch self {
        case .pointing:
            return (Vec2(0, Piste.circleY + 7.5), nil)
        case .shooting:
            let spots = [Vec2(0, 7.5), Vec2(-0.5, 8.2), Vec2(0.6, 7.0), Vec2(-0.3, 9.0), Vec2(0.4, 8.6)]
            let t = spots[throwIndex % spots.count] + Vec2(0, Piste.circleY - 1)
            return (t + Vec2(0.15, 0.5), t)
        case .carreau:
            let t = Vec2(0, Piste.circleY + 6.5 + Double(throwIndex % 3) * 0.5)
            return (t + Vec2(0.12, 0.45), t)
        }
    }

    func makeWorld(throwIndex: Int, seed: UInt64) -> World {
        var w = World(field: TerrainField(kind: terrain, seed: seed), seed: SeededRandom.seed(seed, UInt64(throwIndex)))
        let s = setup(throwIndex: throwIndex)
        w.place(.jack, at: s.jack)
        if let t = s.target { w.place(.boule(.b), at: t) }
        return w
    }

    /// Points for one finished throw. `thrownID` is the player's boule.
    func points(world: World, thrownID: Int, throwIndex: Int) -> Int {
        let s = setup(throwIndex: throwIndex)
        switch self {
        case .pointing:
            guard let b = world.body(thrownID), b.alive, let jack = world.liveJack else { return 0 }
            let gap = b.ground.distance(to: jack.ground) - b.radius - jack.radius
            if gap < 0.05 { return 3 }
            if gap < 0.15 { return 2 }
            if gap < 0.30 { return 1 }
            return 0
        case .shooting:
            guard let start = s.target else { return 0 }
            return Workshop.knocked(world: world, from: start) ? 1 : 0
        case .carreau:
            guard let start = s.target else { return 0 }
            if world.lastThrowWasCarreau { return 2 }
            return Workshop.knocked(world: world, from: start) ? 1 : 0
        }
    }

    private static func knocked(world: World, from start: Vec2) -> Bool {
        guard let target = world.bodies.first(where: { $0.kind == .boule(.b) }) else { return false }
        return !target.alive || target.ground.distance(to: start) >= 0.5
    }

    func stars(for points: Int) -> Int {
        switch self {
        case .pointing: return points >= 11 ? 3 : points >= 7 ? 2 : points >= 3 ? 1 : 0
        case .shooting: return points >= 5 ? 3 : points >= 3 ? 2 : points >= 1 ? 1 : 0
        case .carreau: return points >= 7 ? 3 : points >= 4 ? 2 : points >= 2 ? 1 : 0
        }
    }
}
