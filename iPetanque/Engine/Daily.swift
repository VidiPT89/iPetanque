import Foundation

/// Calendar days as "yyyy-MM-dd", in the Gregorian calendar.
enum DayKey {
    private static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    static func string(from date: Date) -> String {
        let d = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", d.year ?? 2000, d.month ?? 1, d.day ?? 1)
    }

    static func date(from key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    static func daysBetween(_ a: String, _ b: String) -> Int? {
        guard let da = date(from: a), let db = date(from: b) else { return nil }
        return calendar.dateComponents([.day], from: da, to: db).day
    }

    /// The same number for the same day on every device.
    static func seed(_ key: String) -> UInt64 {
        var h: UInt64 = 1_469_598_103_934_665_603
        for byte in key.utf8 {
            h ^= UInt64(byte)
            h = h &* 1_099_511_628_211
        }
        return h
    }
}

enum DailyObjective: String, Codable, Sendable {
    /// Finish holding the point.
    case takePoint
    /// Finish with at least two points.
    case scoreTwo
}

/// Play of the Day: one situation per calendar day, the same on every device.
/// Boules are already on the ground; you have one or two in hand.
struct DailyPlay: Codable, Equatable, Sendable {
    var day: String
    var terrain: TerrainKind
    var objective: DailyObjective
    var jack: Vec2
    var rivalBoules: [Vec2]
    var ownBoules: [Vec2]
    var inHand: Int
    var seed: UInt64

    init(day: String) {
        self.day = day
        let seed = DayKey.seed(day)
        self.seed = seed
        var rng = SeededRandom(seed: seed)
        terrain = TerrainKind.allCases[rng.int(0, TerrainKind.allCases.count - 1)]
        let jack = Vec2(rng.range(-0.8, 0.8), Piste.circleY + rng.range(6.6, 9.0))
        self.jack = jack
        inHand = rng.chance(0.55) ? 2 : 1
        objective = inHand == 2 && rng.chance(0.45) ? .scoreTwo : .takePoint

        var taken: [Vec2] = [jack]
        func free(_ p: Vec2, gap: Double) -> Bool {
            taken.allSatisfy { $0.distance(to: p) >= gap } && Piste.isInside(p)
        }
        func spot(near: Vec2, minR: Double, maxR: Double, front: Bool) -> Vec2 {
            for _ in 0..<60 {
                var a = rng.range(0, 2 * .pi)
                if front { a = .pi + rng.range(-1.2, 1.2) }
                let r = rng.range(minR, maxR)
                let p = near + Vec2.heading(a) * r
                if free(p, gap: 0.09) { return p }
            }
            return near + Vec2(rng.range(-0.6, 0.6), -rng.range(0.4, 0.8))
        }

        let rivalCount = rng.int(2, 3)
        let closest = objective == .scoreTwo ? rng.range(0.22, 0.34) : rng.range(0.08, 0.2)
        var rival: [Vec2] = []
        for i in 0..<rivalCount {
            let p = i == 0 ? spot(near: jack, minR: closest, maxR: closest + 0.01, front: rng.chance(0.6))
                           : spot(near: jack, minR: closest + 0.12, maxR: closest + 0.7, front: rng.chance(0.5))
            rival.append(p)
            taken.append(p)
        }
        rivalBoules = rival
        var own: [Vec2] = []
        if rng.chance(0.6) {
            let p = spot(near: jack, minR: closest + 0.25, maxR: closest + 0.9, front: false)
            own.append(p)
            taken.append(p)
        }
        ownBoules = own
    }

    init(date: Date) {
        self.init(day: DayKey.string(from: date))
    }

    var field: TerrainField { TerrainField(kind: terrain, seed: seed) }

    func makeWorld() -> World {
        var w = World(field: field, seed: seed)
        w.place(.jack, at: jack)
        for p in rivalBoules { w.place(.boule(.b), at: p) }
        for p in ownBoules { w.place(.boule(.a), at: p) }
        return w
    }

    func isAchieved(_ world: World) -> Bool {
        switch objective {
        case .takePoint:
            return Standing(world: world).holder == .a
        case .scoreTwo:
            var rules = MatchRules(format: .singles, target: 13, firstJack: .a)
            rules.end.jackPlaced = true
            rules.end.thrown = [3, 3]
            if case let .points(t, n) = rules.outcome(world: world), t == .a, n >= 2 { return true }
            return false
        }
    }
}
