import XCTest
#if SWIFT_PACKAGE
@testable import PetanqueCore
#else
@testable import iPetanque
#endif

final class RivalTests: XCTestCase {
    private let circle = Vec2(0, Piste.circleY)

    func testTheRivalAlwaysPlaysALegalThrow() {
        for level in RivalLevel.allCases {
            var w = World(field: TerrainField(kind: .square, seed: 4), seed: 4)
            w.place(.jack, at: Vec2(0.2, 8.2))
            w.place(.boule(.a), at: Vec2(0.15, 8.1))
            var r = MatchRules(format: .singles, target: 13, firstJack: .a)
            r.markJackPlaced()
            r.end.thrown = [1, 0]
            r.end.lastThrower = .a
            let plan = Rival.plan(world: w, rules: r, team: .b, level: level, seed: 9)
            XCTAssertTrue(plan.input.style.reach.contains(plan.input.distance), "\(level)")
            XCTAssertLessThan(abs(plan.input.heading), 0.5)
        }
    }

    func testTheRivalJackIsUsuallyGood() {
        var good = 0
        for seed in 0..<10 {
            let field = TerrainField(kind: .square, seed: UInt64(seed))
            let input = Rival.jackThrow(field: field, circle: circle, level: .club, seed: UInt64(seed))
            var rng = SeededRandom(seed: UInt64(seed))
            let thrown = Rival.execute(input, level: .club, rng: &rng)
            if let p = Rival.imagine(field: field, circle: circle, kind: .jack, input: thrown, seed: UInt64(seed)),
               Jack.isValid(p, circle: circle) { good += 1 }
        }
        XCTAssertGreaterThanOrEqual(good, 8)
    }

    func testTheChampionConsidersShootingAClosePoint() {
        var w = World(field: TerrainField(kind: .boulodrome, seed: 2), seed: 2)
        w.place(.jack, at: Vec2(0, 8))
        w.place(.boule(.a), at: Vec2(0, 7.94))
        w.place(.boule(.a), at: Vec2(0.07, 8.02))
        var r = MatchRules(format: .singles, target: 13, firstJack: .a)
        r.markJackPlaced()
        r.end.thrown = [2, 0]
        r.end.lastThrower = .a
        let plan = Rival.plan(world: w, rules: r, team: .b, level: .champion, seed: 3)
        XCTAssertNotEqual(plan.intent, .point, "two boules glued to the jack: the champion shoots")
    }

    /// Same level and same hands, different heads: Ti Chico shoots, Dona Odete points.
    func testTiChicoShootsMoreThanDonaOdete() {
        XCTAssertEqual(RivalPersona.chico.level, RivalPersona.odete.level)
        func shots(_ rival: RivalPersona) -> Int {
            (0..<12).filter { i in
                let seed = UInt64(i)
                var w = World(field: TerrainField(kind: .square, seed: seed), seed: seed)
                w.place(.jack, at: Vec2(0, 8))
                w.place(.boule(.a), at: Vec2(0.05 * Double(i % 5) - 0.1, 7.8))
                var r = MatchRules(format: .singles, target: 13, firstJack: .a)
                r.markJackPlaced()
                r.end.thrown = [1, 0]
                r.end.lastThrower = .a
                return Rival.plan(world: w, rules: r, team: .b, level: rival.level, mood: rival.temperament, seed: seed).intent == .shoot
            }.count
        }
        let chico = shots(.chico), odete = shots(.odete)
        XCTAssertEqual(odete, 0)
        XCTAssertGreaterThanOrEqual(chico, 6)
    }

    func testEveryRivalThrowsAValidJack() {
        for rival in RivalPersona.allCases {
            let d = rival.temperament.jackDistance
            XCTAssertTrue(Jack.isValid(Vec2(0, Piste.circleY + d.lowerBound), circle: circle), rival.name)
            XCTAssertTrue(Jack.isValid(Vec2(0, Piste.circleY + d.upperBound), circle: circle), rival.name)
        }
    }

    /// Plays many single throws at a jack: better levels finish closer on average.
    func testLevelsAreOrdered() {
        func meanDistance(_ level: RivalLevel) -> Double {
            var total = 0.0
            let n = 16
            for seed in 0..<n {
                var w = World(field: TerrainField(kind: .square, seed: UInt64(seed)), seed: UInt64(seed))
                let jack = Vec2(Double(seed % 5) * 0.2 - 0.4, 7.5 + Double(seed % 3) * 0.5)
                w.place(.jack, at: jack)
                var r = MatchRules(format: .singles, target: 13, firstJack: .b)
                r.markJackPlaced()
                let plan = Rival.plan(world: w, rules: r, team: .b, level: level, seed: UInt64(seed) * 7 + 1)
                var rng = SeededRandom(seed: UInt64(seed) * 13 + 5)
                let thrown = Rival.execute(plan.input, level: level, rng: &rng)
                let id = w.launch(.boule(.b), from: circle, input: thrown)
                w.runToRest()
                let b = w.body(id)!
                total += b.alive ? b.ground.distance(to: jack) : 3
            }
            return total / Double(n)
        }
        let beginner = meanDistance(.beginner)
        let club = meanDistance(.club)
        let champion = meanDistance(.champion)
        XCTAssertLessThan(champion, club)
        XCTAssertLessThan(club, beginner)
    }
}
