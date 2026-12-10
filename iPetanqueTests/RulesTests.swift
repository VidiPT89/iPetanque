import XCTest
#if SWIFT_PACKAGE
@testable import PetanqueCore
#else
@testable import iPetanque
#endif

final class RulesTests: XCTestCase {
    private func field() -> TerrainField { TerrainField(kind: .square, seed: 1, flat: true) }

    /// A world with the jack at (0, 8) and boules placed by hand.
    private func world(a: [Vec2] = [], b: [Vec2] = [], jack: Vec2? = Vec2(0, 8)) -> World {
        var w = World(field: field(), seed: 1)
        if let jack { w.place(.jack, at: jack) }
        for p in a { w.place(.boule(.a), at: p) }
        for p in b { w.place(.boule(.b), at: p) }
        return w
    }

    private func rules(_ format: MatchFormat = .singles, thrown: [Int] = [0, 0], last: Team? = nil) -> MatchRules {
        var r = MatchRules(format: format, target: 13, firstJack: .a)
        r.end.jackPlaced = true
        r.end.thrown = thrown
        r.end.lastThrower = last
        return r
    }

    func testFormats() {
        XCTAssertEqual(MatchFormat.singles.boulesPerTeam, 3)
        XCTAssertEqual(MatchFormat.doubles.boulesPerTeam, 6)
        XCTAssertEqual(MatchFormat.triples.boulesPerTeam, 6)
        XCTAssertEqual(MatchFormat.triples.boulesPerPlayer, 2)
    }

    func testJackDistance() {
        let c = Vec2(0, Piste.circleY)
        XCTAssertTrue(Jack.isValid(Vec2(0, 8), circle: c))
        XCTAssertFalse(Jack.isValid(Vec2(0, 6.5), circle: c), "5.5 m is too short")
        XCTAssertFalse(Jack.isValid(Vec2(0, 11.5), circle: c), "10.5 m is too long")
        XCTAssertFalse(Jack.isValid(Vec2(1.8, 8), circle: c), "too close to the rope")
        XCTAssertTrue(Jack.isValid(Jack.placed(circle: c), circle: c))
    }

    func testABadJackPassesToTheOtherSideThenIsPlaced() {
        var r = MatchRules(format: .singles, target: 13, firstJack: .a)
        XCTAssertEqual(r.jackTurn, .a)
        XCTAssertFalse(r.recordJack(at: Vec2(0, 4)))
        XCTAssertEqual(r.jackTurn, .b)
        XCTAssertFalse(r.recordJack(at: nil))
        XCTAssertTrue(r.jackMustBePlaced)
        r.markJackPlaced()
        XCTAssertNil(r.jackTurn)
        // The team that had the jack still plays the first boule.
        let w = world()
        XCTAssertEqual(r.nextThrower(world: w), .a)
    }

    func testTheTeamWithoutThePointPlays() {
        let w = world(a: [Vec2(0, 7.5)], b: [Vec2(0, 7.8)])
        XCTAssertEqual(rules(thrown: [1, 1], last: .b).nextThrower(world: w), .a)
        let w2 = world(a: [Vec2(0, 7.95)], b: [Vec2(0, 7.5)])
        XCTAssertEqual(rules(thrown: [1, 1], last: .a).nextThrower(world: w2), .b)
    }

    func testFirstBouleIsTheJackThrowers() {
        XCTAssertEqual(rules().nextThrower(world: world()), .a)
    }

    func testATeamWithoutBoulesLetsTheOtherPlayOn() {
        let w = world(a: [Vec2(0, 7.9), Vec2(0.3, 8), Vec2(-0.2, 8)], b: [Vec2(0, 7.5)])
        // A holds the point but B... A has no boules left and B is behind: B plays.
        XCTAssertEqual(rules(thrown: [3, 1], last: .a).nextThrower(world: w), .b)
        // B holds the point but has none left: A plays its remaining boules.
        let w2 = world(a: [Vec2(0, 7.5)], b: [Vec2(0, 7.95), Vec2(0.3, 8.1), Vec2(0.4, 8.2)])
        XCTAssertEqual(rules(thrown: [1, 3], last: .b).nextThrower(world: w2), .a)
        XCTAssertNil(rules(thrown: [3, 3], last: .b).nextThrower(world: w2))
    }

    func testEqualDistancesTheLastTeamPlaysAgainThenAlternate() {
        let w = world(a: [Vec2(0.3, 8)], b: [Vec2(-0.3, 8)])
        var r = rules(thrown: [1, 0], last: .a)
        r.recordBoule(by: .b, world: w)
        XCTAssertEqual(r.end.tieRun, 1)
        XCTAssertEqual(r.nextThrower(world: w), .b, "B made it level, B plays again")
        r.recordBoule(by: .b, world: w)
        XCTAssertEqual(r.nextThrower(world: w), .a, "still level: now A")
    }

    func testNoBouleOnTheGroundTheOtherSidePlays() {
        let w = world()
        XCTAssertEqual(rules(thrown: [1, 0], last: .a).nextThrower(world: w), .b)
    }

    func testScoring() {
        // A: 5 cm and 15 cm. B: 10 cm. A scores 1.
        let w = world(a: [Vec2(0, 7.95), Vec2(0, 8.15)], b: [Vec2(0.1, 8)])
        XCTAssertEqual(rules(thrown: [3, 3]).outcome(world: w), .points(.a, 1))
        // A: 5 and 8 cm, B: 30 cm. A scores 2.
        let w2 = world(a: [Vec2(0, 7.95), Vec2(0.08, 8)], b: [Vec2(0.3, 8)])
        XCTAssertEqual(rules(thrown: [3, 3]).outcome(world: w2), .points(.a, 2))
        XCTAssertEqual(rules(thrown: [3, 3]).scoringBoules(world: w2).count, 2)
    }

    func testLevelBestBoulesMakeAVoidEnd() {
        let w = world(a: [Vec2(0.2, 8)], b: [Vec2(-0.2, 8)])
        XCTAssertEqual(rules(thrown: [3, 3]).outcome(world: w), .void)
    }

    func testAllBoulesDeadScoresForWhoeverHasOne() {
        let w = world(a: [Vec2(1, 9)])
        XCTAssertEqual(rules(thrown: [3, 3]).outcome(world: w), .points(.a, 1))
        XCTAssertEqual(rules(thrown: [3, 3]).outcome(world: world()), .void)
    }

    func testDeadJack() {
        var w = world(a: [Vec2(0, 7.9)], b: [Vec2(0, 7.7)])
        w.bodies[0].alive = false
        XCTAssertEqual(rules(thrown: [1, 1]).outcome(world: w), .void, "both still have boules")
        XCTAssertEqual(rules(thrown: [3, 1]).outcome(world: w), .points(.b, 2), "only B has boules left")
        XCTAssertNil(rules(thrown: [1, 1]).nextThrower(world: w))
    }

    func testMatchToThirteenAndToSeven() {
        var r = MatchRules(format: .singles, target: 13, firstJack: .a)
        r.finishEnd(.points(.a, 6), jackAt: Vec2(0.5, 8))
        XCTAssertNil(r.winner)
        XCTAssertEqual(r.end.jackThrower, .a)
        XCTAssertEqual(r.end.circle.x, 0.5, accuracy: 1e-9)
        r.finishEnd(.points(.b, 4), jackAt: Vec2(0, 8))
        XCTAssertEqual(r.end.jackThrower, .b)
        r.finishEnd(.void, jackAt: nil)
        XCTAssertEqual(r.end.jackThrower, .b, "a void end keeps the same jack thrower")
        r.finishEnd(.points(.a, 7), jackAt: Vec2(0, 8))
        XCTAssertEqual(r.winner, .a)
        XCTAssertEqual(r.score, [13, 4])
        XCTAssertFalse(r.isFanny)

        var quick = MatchRules(format: .singles, target: 7, firstJack: .b)
        quick.finishEnd(.points(.b, 4), jackAt: nil)
        quick.finishEnd(.points(.b, 3), jackAt: nil)
        XCTAssertEqual(quick.winner, .b)
        XCTAssertTrue(quick.isFanny)
    }

    func testOneEndIsDecidedByTheFirstPointsAndAVoidEndIsReplayed() {
        var r = MatchRules(format: .singles, target: 1, firstJack: .a)
        r.finishEnd(.void, jackAt: nil)
        XCTAssertNil(r.winner, "a void end is played again")
        XCTAssertEqual(r.end.jackThrower, .a)
        r.finishEnd(.points(.b, 2), jackAt: Vec2(0, 8))
        XCTAssertEqual(r.winner, .b)
        XCTAssertEqual(r.score, [0, 2])
        XCTAssertFalse(r.isFanny, "a single end is never a fanny")
    }

    func testPlayerOrderInTriples() {
        var r = rules(.triples)
        XCTAssertEqual(r.playerIndex(.a), 0)
        r.end.thrown = [2, 0]
        XCTAssertEqual(r.playerIndex(.a), 1)
        r.end.thrown = [5, 0]
        XCTAssertEqual(r.playerIndex(.a), 2)
    }

    func testAFullEndAlwaysFinishes() {
        // Two simple players taking turns by the rules always empty their hands.
        for seed in 0..<6 {
            var w = World(field: TerrainField(kind: .square, seed: UInt64(seed)), seed: UInt64(seed))
            var r = MatchRules(format: .doubles, target: 13, firstJack: .a)
            w.place(.jack, at: Vec2(0, 8))
            r.markJackPlaced()
            var rng = SeededRandom(seed: UInt64(seed))
            var throwsMade = 0
            while let team = r.nextThrower(world: w) {
                let input = ThrowInput(style: .halfLob, heading: rng.range(-0.04, 0.04), distance: rng.range(3.4, 4.6))
                w.launch(.boule(team), from: r.end.circle, input: input)
                w.runToRest()
                r.recordBoule(by: team, world: w)
                throwsMade += 1
                XCTAssertLessThanOrEqual(throwsMade, 12)
            }
            if w.liveJack != nil { XCTAssertEqual(throwsMade, 12) }
            _ = r.outcome(world: w)
        }
    }
}
