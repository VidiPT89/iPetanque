import XCTest
#if SWIFT_PACKAGE
@testable import PetanqueCore
#else
@testable import iPetanque
#endif

final class ProgressTests: XCTestCase {
    func testDailyIsTheSameForTheSameDate() {
        let a = DailyPlay(day: "2026-12-10")
        let b = DailyPlay(day: "2026-12-10")
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.makeWorld(), b.makeWorld())
        XCTAssertNotEqual(DailyPlay(day: "2026-12-11"), a)
    }

    func testDailyStartsWithTheRivalHoldingThePoint() {
        for d in 1...28 {
            let day = String(format: "2027-02-%02d", d)
            let play = DailyPlay(day: day)
            let w = play.makeWorld()
            XCTAssertEqual(Standing(world: w).holder, .b, day)
            XCTAssertFalse(play.isAchieved(w), day)
            XCTAssertTrue(Jack.isValid(play.jack, circle: Vec2(0, Piste.circleY)), day)
            XCTAssertTrue((1...2).contains(play.inHand))
        }
    }

    func testDayKeys() {
        XCTAssertEqual(DayKey.daysBetween("2026-12-31", "2027-01-01"), 1)
        XCTAssertEqual(DayKey.daysBetween("2026-12-10", "2026-12-10"), 0)
        XCTAssertNil(DayKey.daysBetween("nonsense", "2026-12-10"))
    }

    func testDailyStreak() {
        var p = PlayerProgress()
        p.recordDaily(day: "2026-12-01", achieved: true)
        p.recordDaily(day: "2026-12-02", achieved: true)
        p.recordDaily(day: "2026-12-02", achieved: true)
        XCTAssertEqual(p.records.dayStreak, 2)
        p.recordDaily(day: "2026-12-03", achieved: false)
        p.recordDaily(day: "2026-12-03", achieved: true)
        let new = p.recordDaily(day: "2026-12-04", achieved: true)
        XCTAssertEqual(p.records.dayStreak, 4)
        XCTAssertEqual(p.records.bestDayStreak, 4)
        XCTAssertTrue(p.unlocked.contains(.waves))
        XCTAssertTrue(new.isEmpty || new == [.waves])
        p.recordDaily(day: "2026-12-07", achieved: true)
        XCTAssertEqual(p.records.dayStreak, 1)
        XCTAssertEqual(p.records.currentDayStreak(today: "2026-12-08"), 1)
        XCTAssertEqual(p.records.currentDayStreak(today: "2026-12-10"), 0)
    }

    func testRecordsAndUnlocks() {
        var p = PlayerProgress()
        XCTAssertEqual(p.unlocked, [.smooth, .single])
        let s = MatchSummary(kind: .match(.champion), won: true, endsWon: 5, biggestEnd: 4, carreaux: 1, fanny: true)
        let new = p.record(s)
        XCTAssertEqual(p.records.wins, 1)
        XCTAssertEqual(p.records.biggestEnd, 4)
        XCTAssertEqual(p.records.championWins, 1)
        XCTAssertEqual(p.records.fannies, 1)
        XCTAssertEqual(Set(new), [.double, .blued, .copper, .algarve])
    }

    func testTournamentRun() {
        var p = PlayerProgress()
        p.tournamentRound = 0
        for round in 0..<3 {
            p.record(MatchSummary(kind: .tournament(round: round), won: true, endsWon: 3, biggestEnd: 2, carreaux: 0, fanny: false))
            XCTAssertEqual(p.tournamentRound, round + 1)
        }
        let new = p.record(MatchSummary(kind: .tournament(round: 3), won: true, endsWon: 3, biggestEnd: 2, carreaux: 0, fanny: false))
        XCTAssertNil(p.tournamentRound)
        XCTAssertEqual(p.records.cups, 1)
        XCTAssertTrue(new.contains(.oldGold))

        p.tournamentRound = 1
        p.record(MatchSummary(kind: .tournament(round: 1), won: false, endsWon: 1, biggestEnd: 1, carreaux: 0, fanny: false))
        XCTAssertNil(p.tournamentRound, "a defeat ends the run")
    }

    func testTrainingStars() {
        XCTAssertEqual(Workshop.pointing.stars(for: 18), 3)
        XCTAssertEqual(Workshop.shooting.stars(for: 0), 0)
        var p = PlayerProgress()
        p.recordTraining(.pointing, points: 12, carreaux: 0)
        p.recordTraining(.pointing, points: 4, carreaux: 0)
        XCTAssertEqual(p.training["pointing"], 12)
        p.recordTraining(.shooting, points: 5, carreaux: 0)
        XCTAssertEqual(p.trainingStars, 6)
        XCTAssertTrue(p.unlocked.contains(.chrome))
    }

    func testWorkshopScoring() {
        var w = Workshop.pointing.makeWorld(throwIndex: 0, seed: 1)
        let jack = w.liveJack!.ground
        let id = w.place(.boule(.a), at: jack + Vec2(0, -0.08))
        XCTAssertEqual(Workshop.pointing.points(world: w, thrownID: id, throwIndex: 0), 3)
        var w2 = Workshop.carreau.makeWorld(throwIndex: 0, seed: 1)
        let target = Workshop.carreau.setup(throwIndex: 0).target!
        let (h, d) = Launch.aim(at: target, from: Vec2(0, Piste.circleY), style: .shot)
        let shot = w2.launch(.boule(.a), from: Vec2(0, Piste.circleY), input: ThrowInput(style: .shot, heading: h, distance: d))
        w2.runToRest()
        XCTAssertEqual(Workshop.carreau.points(world: w2, thrownID: shot, throwIndex: 0), 2)
    }

    func testSavedDataRoundTrips() throws {
        var p = PlayerProgress()
        p.records.wins = 3
        p.selected = .single
        p.tournamentRound = 2
        let data = try JSONEncoder().encode(p)
        XCTAssertEqual(try JSONDecoder().decode(PlayerProgress.self, from: data), p)
    }

    func testOldOrPartialSavesStillLoad() throws {
        let old = #"{"records":{"wins":4},"unlocked":["double","fromTheFuture"],"selected":"fromTheFuture"}"#
        let p = try JSONDecoder().decode(PlayerProgress.self, from: Data(old.utf8))
        XCTAssertEqual(p.records.wins, 4)
        XCTAssertEqual(p.records.carreaux, 0)
        XCTAssertEqual(p.unlocked, [.smooth, .single, .double])
        XCTAssertEqual(p.selected, .single)

        let s = try JSONDecoder().decode(SettingsData.self, from: Data(#"{"language":"en","target":9}"#.utf8))
        XCTAssertEqual(s.language, .en)
        XCTAssertEqual(s.target, 13)
        XCTAssertEqual(s.appearance, .system)
        XCTAssertTrue(s.haptics)
    }

    func testStoreSavesAndResets() {
        let suite = "iPetanque.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = Store(defaults: defaults)
        var p = PlayerProgress()
        p.records.matches = 7
        XCTAssertTrue(store.save(p))
        var s = SettingsData(language: .pt)
        s.appearance = .dark
        store.save(s)
        XCTAssertEqual(store.loadProgress().records.matches, 7)
        XCTAssertEqual(store.loadSettings().appearance, .dark)
        store.saveMatch(["x": 1])
        XCTAssertEqual(store.loadMatch([String: Int].self), ["x": 1])
        store.resetProgress()
        XCTAssertEqual(store.loadProgress().records.matches, 0)
        XCTAssertNil(store.loadMatch([String: Int].self))
        XCTAssertEqual(store.loadSettings().appearance, .dark)
    }

    func testFirstLanguageFollowsTheSystem() {
        XCTAssertEqual(Language.initial(preferred: ["pt-PT"]), .pt)
        XCTAssertEqual(Language.initial(preferred: ["pt-BR", "en"]), .pt)
        XCTAssertEqual(Language.initial(preferred: ["fr-FR"]), .fr)
        XCTAssertEqual(Language.initial(preferred: ["es-419"]), .es)
        XCTAssertEqual(Language.initial(preferred: ["de-DE"]), .en)
        XCTAssertEqual(Language.initial(preferred: []), .en)
    }

    func testEveryTextExistsInEveryLanguage() {
        for key in L10n.Key.allCases {
            // Same placeholders, in the same order, in every language.
            func placeholders(_ s: String) -> [String] {
                s.components(separatedBy: "%").dropFirst().map { String($0.prefix(1)) }
            }
            for lang in Language.allCases {
                let text = L10n.table(lang)[key] ?? ""
                XCTAssertFalse(text.isEmpty, "\(lang) missing \(key)")
                XCTAssertEqual(placeholders(text), placeholders(L10n.en[key]!), "\(lang) \(key)")
            }
        }
        XCTAssertEqual(L10n.developedBy, "Developed by David Arsénio Martins")
        XCTAssertEqual(L10n.website, "https://ividi.dev/")
        XCTAssertEqual(L10n.github, "https://github.com/VidiPT89/")
    }

    func testDailyTriesCountUpToTheFirstSuccess() throws {
        var p = PlayerProgress()
        p.recordDaily(day: "2026-12-15", achieved: false)
        XCTAssertEqual(p.records.dailyTries, 1)
        XCTAssertNil(p.records.dailySolvedIn)
        p.recordDaily(day: "2026-12-15", achieved: true)
        p.recordDaily(day: "2026-12-15", achieved: false)
        XCTAssertEqual(p.records.dailySolvedIn, 2)
        XCTAssertEqual(p.records.dailyTries, 2)
        let back = try JSONDecoder().decode(PlayerProgress.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(back, p)
        p.recordDaily(day: "2026-12-16", achieved: false)
        XCTAssertNil(p.records.dailySolvedIn)
        XCTAssertEqual(p.records.dailyTries, 1)
    }

    func testAReviewIsAskedOncePerVersionAfterAFewWins() {
        var p = PlayerProgress()
        p.records.wins = 2
        XCTAssertFalse(p.shouldAskForReview(version: "1.1.0"))
        p.records.wins = 3
        XCTAssertTrue(p.shouldAskForReview(version: "1.1.0"))
        p.reviewAskedIn = "1.1.0"
        XCTAssertFalse(p.shouldAskForReview(version: "1.1.0"))
        XCTAssertTrue(p.shouldAskForReview(version: "1.2.0"))
    }

    func testPortugueseIsFromPortugal() {
        let brazilian = ["tela", "configurações", "time ", "você", "arquivo", "celular"]
        for (_, text) in L10n.pt {
            for word in brazilian {
                XCTAssertFalse(text.lowercased().contains(word), "\(word) in \(text)")
            }
        }
    }
}
