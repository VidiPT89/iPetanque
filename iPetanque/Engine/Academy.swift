import Foundation

/// The academy: one lesson for each throw, with an exercise where that throw is the right one.
enum Lesson: String, Codable, CaseIterable, Identifiable, Sendable {
    case roll, halfLob, highLob, shot

    var id: String { rawValue }

    /// The throw the lesson teaches. It is the only one allowed in the exercise.
    var style: ThrowStyle {
        switch self {
        case .roll: return .roll
        case .halfLob: return .halfLob
        case .highLob: return .highLob
        case .shot: return .shot
        }
    }

    /// The name players use on the square, in French.
    var frenchName: String {
        switch self {
        case .roll: return "la roulette"
        case .halfLob: return "la demi-portée"
        case .highLob: return "la portée"
        case .shot: return "le tir"
        }
    }

    var terrain: TerrainKind {
        switch self {
        case .roll: return .boulodrome
        case .halfLob: return .square
        case .highLob: return .square
        case .shot: return .boulodrome
        }
    }

    static let attempts = 5
    static let pointsPerAttempt = 3
    static var maxPoints: Int { attempts * pointsPerAttempt }

    /// The jack, the boules in the way (high lob) and the boule to strike (shot), for one attempt.
    struct Setup: Equatable, Sendable {
        var jack: Vec2
        var guards: [Vec2] = []
        var target: Vec2?
    }

    func setup(attempt: Int) -> Setup {
        let i = attempt % Lesson.attempts
        let c = Piste.circleY
        switch self {
        case .roll:
            let spots = [Vec2(0, 4.5), Vec2(0.25, 4.9), Vec2(-0.3, 4.2), Vec2(0.1, 5.2), Vec2(-0.15, 4.7)]
            return Setup(jack: spots[i] + Vec2(0, c))
        case .halfLob:
            let spots = [Vec2(0, 7.0), Vec2(-0.35, 7.6), Vec2(0.3, 6.6), Vec2(0.15, 8.0), Vec2(-0.2, 7.3)]
            return Setup(jack: spots[i] + Vec2(0, c))
        case .highLob:
            let spots = [Vec2(0, 7.0), Vec2(0.2, 7.5), Vec2(-0.25, 6.6), Vec2(0.1, 7.9), Vec2(-0.1, 7.2)]
            let jack = spots[i] + Vec2(0, c)
            // Two boules side by side, a little short of the jack: a rolling boule cannot get through.
            let dir = (jack - Vec2(0, c)).normalized
            let mid = jack - dir * 0.9
            let side = dir.perpendicular * 0.07
            return Setup(jack: jack, guards: [mid - side, mid + side])
        case .shot:
            let spots = [Vec2(0, 6.8), Vec2(-0.4, 7.4), Vec2(0.45, 6.4), Vec2(-0.2, 8.0), Vec2(0.3, 7.6)]
            let target = spots[i] + Vec2(0, c)
            return Setup(jack: target + Vec2(0.1, 0.35), target: target)
        }
    }

    func makeWorld(attempt: Int, seed: UInt64) -> World {
        var w = World(field: TerrainField(kind: terrain, seed: seed), seed: SeededRandom.seed(seed, UInt64(attempt) + 500))
        let s = setup(attempt: attempt)
        w.place(.jack, at: s.jack)
        for g in s.guards { w.place(.boule(.b), at: g) }
        if let t = s.target { w.place(.boule(.b), at: t) }
        return w
    }

    /// Points and a reason for one finished attempt. `thrownID` is the player's boule.
    func grade(world: World, thrownID: Int, attempt: Int) -> LessonGrade {
        let s = setup(attempt: attempt)
        let circle = Vec2(0, Piste.circleY)
        switch self {
        case .shot:
            guard let start = s.target,
                  let target = world.bodies.first(where: { $0.kind == .boule(.b) }) else { return LessonGrade(points: 0, verdict: .missed) }
            let knocked = !target.alive || target.ground.distance(to: start) >= 0.5
            if world.lastThrowWasCarreau { return LessonGrade(points: 3, verdict: .carreau) }
            guard knocked else { return LessonGrade(points: 0, verdict: .missed) }
            let onTheFly = world.trace?.hitInFlight == true && world.trace?.firstHitID == target.id
            return onTheFly ? LessonGrade(points: 2, verdict: .onTheFly) : LessonGrade(points: 1, verdict: .rafle)
        case .roll, .halfLob, .highLob:
            guard let b = world.body(thrownID), b.alive else { return LessonGrade(points: 0, verdict: .dead) }
            if !s.guards.isEmpty {
                let guards = world.bodies.filter { $0.kind == .boule(.b) }
                let moved = zip(guards, s.guards).contains { !$0.alive || $0.ground.distance(to: $1) > 0.03 }
                if moved || guards.count < s.guards.count { return LessonGrade(points: 0, verdict: .hitGuard) }
            }
            guard let jack = world.liveJack else { return LessonGrade(points: 0, verdict: .dead) }
            let gap = max(0, b.ground.distance(to: jack.ground) - b.radius - jack.radius)
            let cm = Int((gap * 100).rounded())
            let points = gap < 0.05 ? 3 : gap < 0.15 ? 2 : gap < 0.30 ? 1 : 0
            if points > 0 { return LessonGrade(points: points, verdict: .close(cm: cm)) }
            let dir = (jack.ground - circle).normalized
            let rel = b.ground - jack.ground
            let along = rel.dot(dir)
            let lateral = rel.dot(dir.perpendicular)
            if abs(along) >= abs(lateral) {
                let off = Int((max(0, abs(along) - b.radius - jack.radius) * 100).rounded())
                return LessonGrade(points: 0, verdict: along < 0 ? .short(cm: off) : .long(cm: off))
            }
            let off = Int((abs(lateral) * 100).rounded())
            return LessonGrade(points: 0, verdict: lateral < 0 ? .left(cm: off) : .right(cm: off))
        }
    }

    /// Stars for a round of five attempts.
    static func stars(for points: Int) -> Int {
        points >= 11 ? 3 : points >= 7 ? 2 : points >= 3 ? 1 : 0
    }
}

/// Why an attempt scored what it did.
enum LessonVerdict: Equatable, Sendable {
    /// Inside the rings, this many centimetres from the jack.
    case close(cm: Int)
    case short(cm: Int)
    case long(cm: Int)
    case left(cm: Int)
    case right(cm: Int)
    /// Out of the piste.
    case dead
    /// Touched the boules in the way.
    case hitGuard
    /// The boule to strike stayed where it was.
    case missed
    /// Struck after touching the ground first.
    case rafle
    /// Struck on the fly.
    case onTheFly
    case carreau
}

struct LessonGrade: Equatable, Sendable {
    var points: Int
    var verdict: LessonVerdict
}
