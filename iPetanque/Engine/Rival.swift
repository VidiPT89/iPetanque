import Foundation

/// The three levels of the rival. Same rules, same physics, different hands and heads.
enum RivalLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case beginner, club, champion

    var id: String { rawValue }

    /// Standard error of the direction, radians.
    var angleError: Double {
        switch self {
        case .beginner: return 2.4 * .pi / 180
        case .club: return 1.1 * .pi / 180
        case .champion: return 0.45 * .pi / 180
        }
    }

    /// Standard error of the length, as a share of the distance.
    var distanceError: Double {
        switch self {
        case .beginner: return 0.095
        case .club: return 0.045
        case .champion: return 0.018
        }
    }

    /// How many times it walks the terrain in its head before throwing.
    var readingPasses: Int {
        switch self {
        case .beginner: return 0
        case .club: return 1
        case .champion: return 2
        }
    }

    var pointingStyles: [ThrowStyle] {
        switch self {
        case .beginner: return [.halfLob]
        case .club: return [.roll, .halfLob, .highLob]
        case .champion: return [.roll, .halfLob, .highLob]
        }
    }

    /// Imagined throws per candidate.
    var samples: Int {
        switch self {
        case .beginner: return 1
        case .club: return 2
        case .champion: return 4
        }
    }
}

/// What the rival means to do.
enum RivalIntent: String, Codable, Sendable {
    case point, shoot, shootJack
}

struct RivalPlan: Equatable, Sendable {
    var input: ThrowInput
    var intent: RivalIntent
    var expected: Double
}

enum Rival {
    // MARK: Calibration

    /// Finds the throw that stops a body at `target`, by imagining it on the terrain.
    /// With `passes` 0 it ignores the ground's bumps (a beginner does not read the terrain).
    static func calibrate(field: TerrainField, circle: Vec2, kind: BodyKind, style: ThrowStyle,
                          target: Vec2, passes: Int, seed: UInt64) -> ThrowInput {
        let readField = passes > 0 ? field : TerrainField(kind: field.kind, seed: field.seed, flat: true)
        var heading = (target - circle).heading
        var best = ThrowInput(style: style, heading: heading, distance: style.reach.lowerBound)
        for pass in 0...max(passes, 0) {
            let release = Launch.releasePoint(circle: circle, style: style, heading: heading).ground
            let dir = Vec2.heading(heading)
            let wanted = (target - release).dot(dir)
            var lo = style.reach.lowerBound
            var hi = style.reach.upperBound
            var final = Vec2.zero
            for _ in 0..<11 {
                let mid = (lo + hi) / 2
                let input = ThrowInput(style: style, heading: heading, distance: mid)
                let end = imagine(field: readField, circle: circle, kind: kind, input: input, seed: seed)
                final = end ?? release + dir * 30
                let along = (final - release).dot(dir)
                if along < wanted { lo = mid } else { hi = mid }
            }
            best = ThrowInput(style: style, heading: heading, distance: (lo + hi) / 2)
            if pass < passes {
                // Correct the line by what the ground did to it.
                let missAngle = (final - release).heading - (target - release).heading
                heading -= missAngle
            }
        }
        return best
    }

    /// Where a lone body would stop, or nil if it would leave the piste.
    static func imagine(field: TerrainField, circle: Vec2, kind: BodyKind, input: ThrowInput, seed: UInt64) -> Vec2? {
        var w = World(field: field, seed: seed)
        let id = w.launch(kind, from: circle, input: input)
        w.runToRest(maxTime: 20)
        guard let b = w.body(id), b.alive else { return nil }
        return b.ground
    }

    // MARK: Jack

    static func jackThrow(field: TerrainField, circle: Vec2, level: RivalLevel, mood: Temperament = Temperament(), seed: UInt64) -> ThrowInput {
        var rng = SeededRandom(seed: SeededRandom.seed(seed, 77))
        let distance = rng.range(mood.jackDistance.lowerBound, mood.jackDistance.upperBound)
        let target = Vec2(clamp(circle.x + rng.range(-0.5, 0.5), -1.2, 1.2), circle.y + distance)
        return calibrate(field: field, circle: circle, kind: .jack, style: .halfLob, target: target,
                         passes: min(level.readingPasses, 1), seed: seed)
    }

    // MARK: Execution

    /// The same throw, as the rival's hand actually makes it.
    static func execute(_ input: ThrowInput, level: RivalLevel, rng: inout SeededRandom) -> ThrowInput {
        var out = input
        out.heading += rng.gaussian() * level.angleError
        out.distance = clamp(out.distance * (1 + rng.gaussian() * level.distanceError),
                             input.style.reach.lowerBound, input.style.reach.upperBound)
        return out
    }

    // MARK: Choosing a throw

    static func plan(world: World, rules: MatchRules, team: Team, level: RivalLevel, mood: Temperament = Temperament(), seed: UInt64) -> RivalPlan {
        let circle = rules.end.circle
        guard let jack = world.liveJack else {
            return RivalPlan(input: ThrowInput(style: .halfLob, heading: 0, distance: 6), intent: .point, expected: 0)
        }
        var rng = SeededRandom(seed: SeededRandom.seed(seed, 31))
        var candidates: [(ThrowInput, RivalIntent)] = []

        // Pointing at the jack, a touch short: a boule in front also guards the point.
        let toJack = (jack.ground - circle).normalized
        for style in level.pointingStyles {
            let aim = jack.ground - toJack * (level == .champion ? 0.06 : 0.0)
            let input = calibrate(field: world.field, circle: circle, kind: .boule(team), style: style,
                                  target: aim, passes: level.readingPasses, seed: seed)
            candidates.append((input, .point))
        }

        // Shooting the boule that holds the point.
        let standing = Standing(world: world)
        let rivalBest = world.liveBoules(team.other).min {
            $0.ground.distance(to: jack.ground) < $1.ground.distance(to: jack.ground)
        }
        let considersShooting: Bool = {
            guard let rb = rivalBest, standing.holder == team.other else { return false }
            let d = rb.ground.distance(to: jack.ground)
            switch level {
            case .beginner: return d < 0.12 && rng.chance(0.2)
            case .club: return d < mood.shootWithin ?? 0.45
            case .champion: return d < mood.shootWithin ?? 0.7
            }
        }()
        if considersShooting, let target = rivalBest {
            let (h, d) = Launch.aim(at: target.ground, from: circle, style: .shot)
            candidates.append((ThrowInput(style: .shot, heading: h, distance: d), .shoot))
        }
        // The champion also looks at shooting the jack when the other side holds several points.
        if level == .champion, case let .points(t, n) = rules.outcome(world: world), t == team.other, n >= 2 {
            let (h, d) = Launch.aim(at: jack.ground, from: circle, style: .shot)
            candidates.append((ThrowInput(style: .shot, heading: h, distance: d), .shootJack))
        }

        var bestPlan: RivalPlan?
        var bestLiking = -Double.infinity
        for (index, (input, intent)) in candidates.enumerated() {
            var total = 0.0
            for s in 0..<level.samples {
                var sampleRng = SeededRandom(seed: SeededRandom.seed(seed, UInt64(index * 16 + s)))
                let thrown = execute(input, level: level, rng: &sampleRng)
                var w = world
                w.rng = SeededRandom(seed: SeededRandom.seed(seed, UInt64(index), UInt64(s), 5))
                w.launch(.boule(team), from: circle, input: thrown)
                w.runToRest(maxTime: 20)
                var after = rules
                after.recordBoule(by: team, world: w)
                total += value(of: w, rules: after, for: team, level: level)
            }
            let mean = total / Double(level.samples)
            var liking = mean
            if intent == .shoot { liking += mood.shootBonus }
            if input.style == .highLob { liking += mood.highLobBonus }
            if liking > bestLiking + 1e-9 {
                bestLiking = liking
                bestPlan = RivalPlan(input: input, intent: intent, expected: mean)
            }
        }
        return bestPlan ?? RivalPlan(input: candidates[0].0, intent: .point, expected: 0)
    }

    /// How good a position is for `team`, in points, roughly.
    static func value(of world: World, rules: MatchRules, for team: Team, level: RivalLevel) -> Double {
        guard let jack = world.liveJack else {
            switch rules.outcome(world: world) {
            case let .points(t, n): return t == team ? Double(n) : -Double(n)
            case .void: return -0.2
            }
        }
        let standing = Standing(world: world)
        let mine = standing.best[team.rawValue]
        let theirs = standing.best[team.other.rawValue]
        var v = 0.0
        if case let .points(t, n) = rules.outcome(world: world) {
            v = t == team ? Double(n) + 0.4 : -Double(n) - 0.4
        }
        if mine.isFinite && theirs.isFinite {
            v += clamp((theirs - mine) / 0.4, -1, 1) * 0.35
        } else if mine.isFinite {
            v += 0.2
        }
        if level == .champion {
            let toJack = (jack.ground - rules.end.circle).normalized
            for b in world.liveBoules(team) {
                let rel = jack.ground - b.ground
                let ahead = rel.dot(toJack)
                let side = abs(rel.dot(toJack.perpendicular))
                if ahead > 0.05 && ahead < 0.6 && side < 0.12 { v += 0.12 }
            }
        }
        return v
    }
}

extension TerrainField {
    /// The same terrain without its bumps.
    init(kind: TerrainKind, seed: UInt64, flat: Bool) {
        self.init(kind: kind, seed: seed)
        if flat { features = [] }
    }
}
