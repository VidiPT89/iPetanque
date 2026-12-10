import XCTest
#if SWIFT_PACKAGE
@testable import PetanqueCore
#else
@testable import iPetanque
#endif

final class PhysicsTests: XCTestCase {
    private let circle = Vec2(0, Piste.circleY)

    private func world(_ kind: TerrainKind, flat: Bool = true) -> World {
        World(field: TerrainField(kind: kind, seed: 7, flat: flat), seed: 11)
    }

    func testFlightLandsWhereTheMarkSays() {
        for style in ThrowStyle.allCases {
            var w = world(.square)
            let input = ThrowInput(style: style, heading: 0, distance: style == .roll ? 2 : 6)
            let id = w.launch(.boule(.a), from: circle, input: input)
            var events: [PhysicsEvent] = []
            while !events.contains(where: { if case .landed = $0 { return true }; return false }) {
                w.step(&events)
            }
            let landing = w.body(id)!.firstLanding!
            let mark = Launch.landingPoint(circle: circle, input: input)
            XCTAssertEqual(landing.distance(to: mark), 0, accuracy: 0.05, "\(style)")
        }
    }

    func testEveryTerrainStopsABouleAndOrdersByGrip() {
        var stops: [TerrainKind: Double] = [:]
        for kind in TerrainKind.allCases {
            var w = world(kind)
            let id = w.launch(.boule(.a), from: circle, input: ThrowInput(style: .halfLob, heading: 0, distance: 4))
            w.runToRest()
            let b = w.body(id)!
            XCTAssertTrue(b.resting, "\(kind)")
            XCTAssertEqual(b.p.z, b.radius, accuracy: 1e-9)
            stops[kind] = b.alive ? b.ground.y : 99
        }
        // Wet sand barely rolls; pine needles and clay roll far.
        XCTAssertLessThan(stops[.beach]!, stops[.garden]!)
        XCTAssertLessThan(stops[.garden]!, stops[.square]!)
        XCTAssertLessThan(stops[.square]!, stops[.pines]!)
    }

    func testHighLobRollsLessThanHalfLobWhichRollsLessThanRoll() {
        func roll(_ style: ThrowStyle, _ d: Double) -> Double {
            var w = world(.square)
            let id = w.launch(.boule(.a), from: circle, input: ThrowInput(style: style, heading: 0, distance: d))
            w.runToRest()
            let b = w.body(id)!
            return b.ground.y - b.firstLanding!.y
        }
        XCTAssertLessThan(roll(.highLob, 6), roll(.halfLob, 6))
        XCTAssertLessThan(roll(.halfLob, 3), roll(.roll, 3))
    }

    func testABouleReachesTheJackDistanceWithAHalfLob() {
        var w = world(.square)
        let id = w.launch(.boule(.a), from: circle, input: ThrowInput(style: .halfLob, heading: 0, distance: 4.2))
        w.runToRest()
        let y = w.body(id)!.ground.y
        XCTAssertGreaterThan(y, 6.5)
        XCTAssertLessThan(y, 10.5)
    }

    func testBouleOnBouleMovesTheStruckOne() {
        var w = world(.boulodrome)
        let target = w.place(.boule(.b), at: Vec2(0, 5))
        let id = w.launch(.boule(.a), from: circle, input: ThrowInput(style: .roll, heading: 0, distance: 1.5))
        let events = w.runToRest()
        XCTAssertTrue(events.contains { if case let .hit(_, _, _, _, wood) = $0 { return !wood }; return false })
        let t = w.body(target)!
        XCTAssertTrue(!t.alive || t.ground.y > 5.05)
        XCTAssertLessThan(w.body(id)!.ground.y, t.alive ? t.ground.y : 99)
    }

    func testTheJackFliesFarWhenStruck() {
        var w = world(.boulodrome)
        let jack = w.place(.jack, at: Vec2(0, 4))
        w.launch(.boule(.a), from: circle, input: ThrowInput(style: .roll, heading: 0, distance: 1.2))
        let events = w.runToRest()
        XCTAssertTrue(events.contains { if case let .hit(_, _, _, _, wood) = $0 { return wood }; return false })
        let j = w.body(jack)!
        XCTAssertTrue(!j.alive || j.ground.y > 5)
    }

    func testAShotDeadOnIsACarreau() {
        var w = world(.boulodrome)
        let spot = Vec2(0, 7.5)
        let target = w.place(.boule(.b), at: spot)
        let (h, d) = Launch.aim(at: spot, from: circle, style: .shot)
        let id = w.launch(.boule(.a), from: circle, input: ThrowInput(style: .shot, heading: h, distance: d))
        w.runToRest()
        XCTAssertTrue(w.lastThrowWasCarreau)
        XCTAssertLessThan(w.body(id)!.ground.distance(to: spot), 0.3)
        let t = w.body(target)!
        XCTAssertTrue(!t.alive || t.ground.distance(to: spot) > 0.6)
    }

    func testAShotThatMissesIsNoCarreau() {
        var w = world(.boulodrome)
        w.place(.boule(.b), at: Vec2(0, 7.5))
        let (h, d) = Launch.aim(at: Vec2(0.6, 7.5), from: circle, style: .shot)
        w.launch(.boule(.a), from: circle, input: ThrowInput(style: .shot, heading: h, distance: d))
        w.runToRest()
        XCTAssertFalse(w.lastThrowWasCarreau)
    }

    func testABouleOverTheRopeIsDead() {
        var w = world(.boulodrome)
        let id = w.launch(.boule(.a), from: circle, input: ThrowInput(style: .halfLob, heading: 0.4, distance: 6))
        let events = w.runToRest()
        XCTAssertFalse(w.body(id)!.alive)
        XCTAssertTrue(events.contains { if case .dead = $0 { return true }; return false })
    }

    func testSideSpinCurvesTheRoll() {
        func endX(_ spin: Double) -> Double {
            var w = world(.square)
            let id = w.launch(.boule(.a), from: circle, input: ThrowInput(style: .roll, heading: 0, distance: 2, sideSpin: spin))
            w.runToRest()
            return w.body(id)!.ground.x
        }
        XCTAssertGreaterThan(endX(1), endX(0) + 0.05)
        XCTAssertLessThan(endX(-1), endX(0) - 0.05)
    }

    func testBackspinShortensTheRoll() {
        func endY(_ back: Double) -> Double {
            var w = world(.square)
            let id = w.launch(.boule(.a), from: circle, input: ThrowInput(style: .halfLob, heading: 0, distance: 4, backSpin: back))
            w.runToRest()
            return w.body(id)!.ground.y
        }
        XCTAssertLessThan(endY(0.8), endY(0) - 0.3)
    }

    func testTheGroundBumpsNudgeARollingBoule() {
        var flat = world(.pines, flat: true)
        var rough = World(field: TerrainField(kind: .pines, seed: 7), seed: 11)
        let input = ThrowInput(style: .roll, heading: 0, distance: 2.5)
        let a = flat.launch(.boule(.a), from: circle, input: input)
        let b = rough.launch(.boule(.a), from: circle, input: input)
        flat.runToRest()
        rough.runToRest()
        XCTAssertNotEqual(flat.body(a)!.p, rough.body(b)!.p)
    }

    func testTheSameSeedGivesTheSameResult() {
        func run() -> Vec3 {
            var w = World(field: TerrainField(kind: .garden, seed: 3), seed: 99)
            w.place(.jack, at: Vec2(0.2, 8))
            let id = w.launch(.boule(.a), from: circle, input: ThrowInput(style: .halfLob, heading: 0.02, distance: 4.5))
            w.runToRest()
            return w.body(id)!.p
        }
        XCTAssertEqual(run(), run())
    }

    func testCalibrationFindsTheJack() {
        let field = TerrainField(kind: .square, seed: 5)
        let target = Vec2(0.3, 8)
        for style in [ThrowStyle.roll, .halfLob, .highLob] {
            let input = Rival.calibrate(field: field, circle: circle, kind: .boule(.a), style: style,
                                        target: target, passes: 2, seed: 1)
            let end = Rival.imagine(field: field, circle: circle, kind: .boule(.a), input: input, seed: 1)
            XCTAssertNotNil(end, "\(style)")
            XCTAssertLessThan(end!.distance(to: target), 0.25, "\(style)")
        }
    }
}
