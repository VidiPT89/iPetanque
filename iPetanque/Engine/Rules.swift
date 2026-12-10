import Foundation

enum MatchFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case singles, doubles, triples

    var id: String { rawValue }
    var playersPerTeam: Int {
        switch self {
        case .singles: return 1
        case .doubles: return 2
        case .triples: return 3
        }
    }

    var boulesPerPlayer: Int { self == .triples ? 2 : 3 }
    var boulesPerTeam: Int { playersPerTeam * boulesPerPlayer }
}

enum EndOutcome: Codable, Equatable, Sendable {
    case points(Team, Int)
    case void

    var winner: Team? {
        if case let .points(t, _) = self { return t }
        return nil
    }

    var points: Int {
        if case let .points(_, n) = self { return n }
        return 0
    }
}

/// Who is closest, from a set of live boules and the jack.
struct Standing: Equatable, Sendable {
    /// Closest distance per team, `.infinity` when a team has no live boule.
    var best: [Double]

    /// Two distances closer than this count as equal.
    static let tolerance = 0.0005

    init(world: World) {
        var best = [Double.infinity, Double.infinity]
        if let jack = world.liveJack {
            for b in world.liveBoules {
                guard let t = b.kind.team else { continue }
                best[t.rawValue] = min(best[t.rawValue], b.ground.distance(to: jack.ground))
            }
        }
        self.best = best
    }

    /// The team holding the point, or nil if level or nobody is on the ground.
    var holder: Team? {
        let a = best[0], b = best[1]
        if a.isInfinite && b.isInfinite { return nil }
        if abs(a - b) <= Standing.tolerance { return nil }
        return a < b ? .a : .b
    }

    var isTied: Bool {
        let a = best[0], b = best[1]
        return !a.isInfinite && !b.isInfinite && abs(a - b) <= Standing.tolerance
    }
}

/// One end ("mène"): the jack, the circle and the boules thrown so far.
struct EndState: Codable, Equatable, Sendable {
    var jackThrower: Team
    var circle: Vec2
    var jackPlaced = false
    var jackAttempts = 0
    var thrown = [0, 0]
    var lastThrower: Team?
    /// How many throws in a row have ended with the two best boules level.
    var tieRun = 0

    init(jackThrower: Team, circle: Vec2) {
        self.jackThrower = jackThrower
        self.circle = circle
    }

    var anyBouleThrown: Bool { thrown[0] + thrown[1] > 0 }
}

enum Jack {
    /// The jack is good between 6 and 10 metres from the circle and clear of the ropes.
    static func isValid(_ p: Vec2, circle: Vec2) -> Bool {
        let d = p.distance(to: circle)
        return d >= Piste.jackMin && d <= Piste.jackMax
            && abs(p.x) <= Piste.halfWidth - Piste.jackEdgeMargin
            && p.y <= Piste.length - Piste.jackEdgeMargin
    }

    /// Where the jack goes when it cannot be thrown well twice: placed by hand, middle distance.
    static func placed(circle: Vec2) -> Vec2 {
        Vec2(clamp(circle.x, -1, 1), circle.y + 7.5)
    }
}

/// The rules of a match: order of play, scoring, ends and the winner.
struct MatchRules: Codable, Equatable, Sendable {
    var format: MatchFormat
    var target: Int
    var score = [0, 0]
    var endNumber = 1
    var end: EndState
    var winner: Team?
    var history: [EndOutcome] = []

    init(format: MatchFormat, target: Int, firstJack: Team) {
        self.format = format
        self.target = target
        end = EndState(jackThrower: firstJack, circle: Vec2(0, Piste.circleY))
    }

    func remaining(_ team: Team) -> Int { format.boulesPerTeam - end.thrown[team.rawValue] }

    /// Which player of the team throws next (0-based), for doubles and triples.
    func playerIndex(_ team: Team) -> Int {
        min(end.thrown[team.rawValue] / format.boulesPerPlayer, format.playersPerTeam - 1)
    }

    /// Who throws the jack now, or nil when it is already on the ground.
    var jackTurn: Team? {
        guard !end.jackPlaced else { return nil }
        return end.jackAttempts == 0 ? end.jackThrower : end.jackThrower.other
    }

    /// Records a jack throw. Returns true if the jack stands.
    mutating func recordJack(at p: Vec2?) -> Bool {
        if let p, Jack.isValid(p, circle: end.circle) {
            end.jackPlaced = true
            return true
        }
        end.jackAttempts += 1
        return false
    }

    /// After two bad jacks, it is placed by hand.
    var jackMustBePlaced: Bool { !end.jackPlaced && end.jackAttempts >= 2 }

    mutating func markJackPlaced() { end.jackPlaced = true }

    /// Records a boule throw, after everything has stopped.
    mutating func recordBoule(by team: Team, world: World) {
        end.thrown[team.rawValue] += 1
        end.lastThrower = team
        end.tieRun = Standing(world: world).isTied ? end.tieRun + 1 : 0
    }

    /// The team to throw the next boule, or nil when the end is over.
    func nextThrower(world: World) -> Team? {
        guard end.jackPlaced else { return nil }
        guard world.liveJack != nil else { return nil }
        let leftA = remaining(.a), leftB = remaining(.b)
        if leftA == 0 && leftB == 0 { return nil }
        if leftA == 0 { return .b }
        if leftB == 0 { return .a }
        guard end.anyBouleThrown, let last = end.lastThrower else { return end.jackThrower }
        let standing = Standing(world: world)
        if standing.isTied {
            // The team that made it level plays again, then it alternates.
            return end.tieRun <= 1 ? last : last.other
        }
        guard let holder = standing.holder else {
            // No boule on the ground: the other side plays.
            return last.other
        }
        return holder.other
    }

    /// The result of the end once nobody is left to play, or the jack is dead.
    func outcome(world: World) -> EndOutcome {
        let leftA = remaining(.a), leftB = remaining(.b)
        guard let jack = world.liveJack else {
            if leftA > 0 && leftB > 0 { return .void }
            if leftA > 0 { return .points(.a, leftA) }
            if leftB > 0 { return .points(.b, leftB) }
            return .void
        }
        let standing = Standing(world: world)
        guard let winner = standing.holder else { return .void }
        let rivalBest = standing.best[winner.other.rawValue]
        let n = world.liveBoules(winner).filter {
            $0.ground.distance(to: jack.ground) < rivalBest - Standing.tolerance
        }.count
        return n > 0 ? .points(winner, n) : .void
    }

    /// The boules that score, closest first.
    func scoringBoules(world: World) -> [Int] {
        guard case let .points(team, _) = outcome(world: world), let jack = world.liveJack else { return [] }
        let rivalBest = Standing(world: world).best[team.other.rawValue]
        return world.liveBoules(team)
            .map { ($0.id, $0.ground.distance(to: jack.ground)) }
            .filter { $0.1 < rivalBest - Standing.tolerance }
            .sorted { $0.1 < $1.1 }
            .map(\.0)
    }

    /// Adds the end to the score and sets up the next one.
    mutating func finishEnd(_ result: EndOutcome, jackAt: Vec2?) {
        history.append(result)
        var nextThrower = end.jackThrower
        var circle = end.circle
        if case let .points(team, n) = result {
            score[team.rawValue] += n
            nextThrower = team
            if let j = jackAt {
                circle = Vec2(clamp(j.x, -1.2, 1.2), Piste.circleY)
            }
            if score[team.rawValue] >= target {
                winner = team
            }
        }
        endNumber += 1
        end = EndState(jackThrower: nextThrower, circle: circle)
    }

    var isOver: Bool { winner != nil }

    /// Winning 13 to 0 (or 7 to 0): a fanny.
    /// Winning without the other side scoring, in a real match (not a single end).
    var isFanny: Bool {
        guard let w = winner, target >= 7 else { return false }
        return score[w.other.rawValue] == 0
    }
}
