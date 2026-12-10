import XCTest
#if SWIFT_PACKAGE
@testable import PetanqueCore
#else
@testable import iPetanque
#endif

final class AcademyTests: XCTestCase {
    private let circle = Vec2(0, Piste.circleY)

    /// Tries a fan of throws with one style and returns the best grade.
    private func best(_ lesson: Lesson, attempt: Int, style: ThrowStyle, seed: UInt64 = 7) -> LessonGrade {
        let s = lesson.setup(attempt: attempt)
        let aimAt = s.target ?? s.jack
        let heading = Launch.aim(at: aimAt, from: circle, style: style).heading
        var top = LessonGrade(points: -1, verdict: .missed)
        let steps = 240
        for k in 0...steps {
            let d = style.reach.lowerBound + (style.reach.upperBound - style.reach.lowerBound) * Double(k) / Double(steps)
            for off in [-0.004, 0.0, 0.004] {
                var w = lesson.makeWorld(attempt: attempt, seed: seed)
                let id = w.launch(.boule(.a), from: circle, input: ThrowInput(style: style, heading: heading + off, distance: d))
                _ = w.runToRest()
                let g = lesson.grade(world: w, thrownID: id, attempt: attempt)
                if g.points > top.points { top = g }
                if top.points == 3 { return top }
            }
        }
        return top
    }

    func testEveryAttemptCanBeDoneWithTheLessonsThrow() {
        for lesson in Lesson.allCases {
            for a in 0..<Lesson.attempts {
                let g = best(lesson, attempt: a, style: lesson.style)
                XCTAssertGreaterThanOrEqual(g.points, lesson == .shot ? 2 : 3, "\(lesson) attempt \(a): \(g)")
            }
        }
    }

    func testRollingIntoTheGuardsScoresNothing() {
        for a in 0..<Lesson.attempts {
            let g = best(.highLob, attempt: a, style: .roll)
            XCTAssertEqual(g.points, 0, "attempt \(a): \(g)")
        }
    }

    func testSetupsAreInsideThePisteAndTheGuardsBlockTheWay() {
        for lesson in Lesson.allCases {
            for a in 0..<Lesson.attempts {
                let s = lesson.setup(attempt: a)
                XCTAssertTrue(Piste.isInside(s.jack))
                for g in s.guards { XCTAssertLessThan(g.distance(to: s.jack), 1.0) }
                if s.guards.count == 2 {
                    let gap = s.guards[0].distance(to: s.guards[1]) - 2 * Material.bouleRadius
                    XCTAssertLessThan(gap, 2 * Material.bouleRadius)
                }
            }
        }
    }

    func testAMissIsExplainedByItsSide() {
        let lesson = Lesson.halfLob
        let s = lesson.setup(attempt: 0)
        func verdict(at p: Vec2) -> LessonVerdict {
            var w = lesson.makeWorld(attempt: 0, seed: 1)
            let id = w.place(.boule(.a), at: p)
            return lesson.grade(world: w, thrownID: id, attempt: 0).verdict
        }
        guard case .short = verdict(at: s.jack + Vec2(0, -0.8)) else { return XCTFail("short") }
        guard case .long = verdict(at: s.jack + Vec2(0, 0.8)) else { return XCTFail("long") }
        guard case .left = verdict(at: s.jack + Vec2(-0.8, 0)) else { return XCTFail("left") }
        guard case .right = verdict(at: s.jack + Vec2(0.8, 0)) else { return XCTFail("right") }
        guard case .close = verdict(at: s.jack + Vec2(0, -0.1)) else { return XCTFail("close") }
    }

    func testStarsAndProgressKeepTheBest() {
        XCTAssertEqual(Lesson.stars(for: 0), 0)
        XCTAssertEqual(Lesson.stars(for: 3), 1)
        XCTAssertEqual(Lesson.stars(for: 7), 2)
        XCTAssertEqual(Lesson.stars(for: 15), 3)
        var p = PlayerProgress()
        p.recordLesson(.roll, points: 9)
        p.recordLesson(.roll, points: 4)
        p.recordLesson(.shot, points: 12, carreaux: 2)
        XCTAssertEqual(p.lessons["roll"], 9)
        XCTAssertEqual(p.academyStars, 5)
        XCTAssertEqual(p.records.carreaux, 2)
        let data = try! JSONEncoder().encode(p)
        XCTAssertEqual(try JSONDecoder().decode(PlayerProgress.self, from: data), p)
        let old = try! JSONDecoder().decode(PlayerProgress.self, from: Data("{}".utf8))
        XCTAssertTrue(old.lessons.isEmpty)
    }
}
