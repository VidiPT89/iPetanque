import SwiftUI
import Observation

enum Route: Hashable {
    case setup(twoPlayers: Bool)
    case training
    case academy
    case lesson(Lesson)
    case daily
    case tournament
    case collection
    case records
    case rules
}

@MainActor
@Observable
final class AppModel {
    let store: Store
    let uiTesting: Bool

    var settings: SettingsData {
        didSet {
            guard settings != oldValue else { return }
            store.save(settings)
            applyFeedbackSettings()
        }
    }

    var progress: PlayerProgress
    var path: [Route] = []
    var activeMatch: MatchConfig?
    var showSettings = false
    var introFinished: Bool
    var saveFailedNotice = false
    private(set) var savedMatch: MatchSnapshot?
    /// The snapshot to resume the active match from, if any.
    @ObservationIgnored var resumeSnapshot: MatchSnapshot?
    /// Debug builds only: open the view from above once the demo match is on screen.
    @ObservationIgnored var demoTopView = false
    /// Debug builds only: shoot the rival's boule in the demo match.
    @ObservationIgnored var demoShot = false
    private var saveFailedShown = false

    init() {
        let testing = ProcessInfo.processInfo.arguments.contains("-uiTesting")
        uiTesting = testing
        store = Store.make(uiTesting: testing)
        var loaded = store.loadSettings()
        if testing { loaded = SettingsData(language: .en) }
        settings = loaded
        progress = store.loadProgress()
        savedMatch = store.loadMatch(MatchSnapshot.self)
        introFinished = testing && !ProcessInfo.processInfo.arguments.contains("-showIntro")
        applyFeedbackSettings()
        #if DEBUG
        applyDebugArguments()
        #endif
    }

    #if DEBUG
    /// Debug builds only: open a screen or a demo directly, for screenshots.
    private func applyDebugArguments() {
        let args = ProcessInfo.processInfo.arguments
        func value(_ flag: String) -> String? {
            guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        if let lang = value("-lang").flatMap(Language.init(rawValue:)) { settings.language = lang }
        if let look = value("-appearance").flatMap(Appearance.init(rawValue:)) { settings.appearance = look }
        if let t = value("-terrain").flatMap(TerrainKind.init(rawValue:)) { progress.terrain = t }
        if args.contains("-skipIntro") { introFinished = true }
        switch value("-route") {
        case "setup": path = [.setup(twoPlayers: false)]
        case "training": path = [.training]
        case "academy": path = [.academy]
        case let r? where r.hasPrefix("lesson."):
            if let l = Lesson(rawValue: String(r.dropFirst(7))) { path = [.academy, .lesson(l)] }
        case let r? where r.hasPrefix("play."):
            if let l = Lesson(rawValue: String(r.dropFirst(5))) { path = [.academy, .lesson(l)]; startLesson(l) }
        case "daily": path = [.daily]
        case "tournament": path = [.tournament]
        case "collection": path = [.collection]
        case "records": path = [.records]
        case "rules": path = [.rules]
        case "settings": showSettings = true
        default: break
        }
        if let demo = value("-demo") {
            introFinished = true
            let level: RivalLevel = demo == "measure" ? .champion : .club
            let config = MatchConfig(mode: .versus(level), format: .singles, terrain: progress.terrain, target: 13,
                                     playerSet: progress.selected, seed: 20_261_210)
            // Half-way through an end: the rival holds the point and it is the player's turn.
            var rules = MatchRules(format: .singles, target: 13, firstJack: .a)
            rules.markJackPlaced()
            rules.score = [6, 5]
            rules.endNumber = 4
            rules.end.thrown = [1, 2]
            rules.end.lastThrower = .b
            if demo == "lost" {
                // Every boule is down and the rival's point ends the match.
                rules.score = [6, 12]
                rules.end.thrown = [3, 3]
            }
            if demo == "won" {
                rules.score = [12, 6]
                rules.end.thrown = [3, 3]
            }
            var world = World(field: TerrainField(kind: config.terrain, seed: config.seed), seed: config.seed)
            world.place(.jack, at: Vec2(0.15, 8.3))
            world.place(.boule(demo == "won" ? .a : .b), at: Vec2(0.06, 8.16))
            world.place(.boule(demo == "won" ? .b : .a), at: Vec2(0.36, 8.06))
            world.place(.boule(.b), at: Vec2(-0.48, 8.92))
            resumeSnapshot = MatchSnapshot(config: config, rules: rules, world: world, stats: MatchStats(), training: nil, daily: nil,
                                           lastHumanTeam: .a, seedCounter: 1, style: .halfLob)
            demoTopView = demo == "measure"
            demoShot = demo == "carreau"
            activeMatch = config
        }
    }
    #endif

    var lang: Language { settings.language }

    func t(_ key: L10n.Key) -> String { L10n.text(key, settings.language) }

    func t(_ key: L10n.Key, _ args: CVarArg...) -> String {
        String(format: L10n.text(key, settings.language), arguments: args)
    }

    var today: String { DayKey.string(from: Date()) }
    var daily: DailyPlay { DailyPlay(day: today) }
    var dailyDoneToday: Bool { progress.records.lastDailyWin == today }

    // MARK: Saving

    func saveProgress() {
        if !store.save(progress) && !saveFailedShown {
            saveFailedShown = true
            saveFailedNotice = true
        }
    }

    func saveMatch(_ s: MatchSnapshot) {
        savedMatch = s
        store.saveMatch(s)
    }

    func clearSavedMatch() {
        savedMatch = nil
        store.saveMatch(Optional<MatchSnapshot>.none)
    }

    private func applyFeedbackSettings() {
        SoundEngine.shared.effectsEnabled = settings.effects
        SoundEngine.shared.ambienceEnabled = settings.ambience
        Haptics.shared.enabled = settings.haptics
    }

    // MARK: Records

    func record(_ s: MatchSummary) -> [BouleSet] {
        let new = progress.record(s)
        saveProgress()
        return new
    }

    func recordTraining(_ w: Workshop, points: Int, carreaux: Int) -> [BouleSet] {
        let new = progress.recordTraining(w, points: points, carreaux: carreaux)
        saveProgress()
        return new
    }

    func recordLesson(_ l: Lesson, points: Int, carreaux: Int) -> [BouleSet] {
        let new = progress.recordLesson(l, points: points, carreaux: carreaux)
        saveProgress()
        return new
    }

    func recordDaily(day: String, achieved: Bool, carreaux: Int) -> [BouleSet] {
        let new = progress.recordDaily(day: day, achieved: achieved, carreaux: carreaux)
        saveProgress()
        return new
    }

    func select(_ set: BouleSet) {
        guard progress.unlocked.contains(set), progress.selected != set else { return }
        progress.selected = set
        saveProgress()
    }

    func setTerrain(_ t: TerrainKind) {
        guard progress.terrain != t else { return }
        progress.terrain = t
        saveProgress()
    }

    func resetAll() {
        store.resetProgress()
        progress = PlayerProgress()
        savedMatch = nil
        saveProgress()
    }

    // MARK: Starting games

    func newSeed() -> UInt64 { UInt64.random(in: 1...UInt64.max) }

    /// "Play" on home: a singles match on the chosen terrain at the last level.
    func quickPlay() {
        let rival = lastRival
        start(MatchConfig(mode: .versus(rival.level), format: progress.format, terrain: progress.terrain,
                          target: settings.target, playerSet: progress.selected, seed: newSeed(), rival: rival))
    }

    var lastRival: RivalPersona { progress.rival ?? .forLevel(progress.level) }

    /// Against `rival`, or two players on this device when it is nil.
    func startMatch(format: MatchFormat, terrain: TerrainKind, rival: RivalPersona?, target: Int? = nil) {
        progress.format = format
        progress.terrain = terrain
        if let rival {
            progress.rival = rival
            progress.level = rival.level
        }
        saveProgress()
        start(MatchConfig(mode: rival.map { .versus($0.level) } ?? .twoPlayers, format: format, terrain: terrain,
                          target: target ?? settings.target, playerSet: progress.selected, seed: newSeed(), rival: rival))
    }

    func startTraining(_ w: Workshop) {
        start(MatchConfig(mode: .training(w), format: .singles, terrain: w.terrain, target: 13,
                          playerSet: progress.selected, seed: newSeed()))
    }

    func startLesson(_ l: Lesson) {
        start(MatchConfig(mode: .lesson(l), format: .singles, terrain: l.terrain, target: 13,
                          playerSet: progress.selected, seed: newSeed()))
    }

    func startDaily() {
        let d = daily
        start(MatchConfig(mode: .daily(d.day), format: .singles, terrain: d.terrain, target: 13,
                          playerSet: progress.selected, seed: d.seed))
    }

    func startTournamentRound() {
        let round = progress.tournamentRound ?? 0
        if progress.tournamentRound == nil {
            progress.tournamentRound = 0
            saveProgress()
        }
        let r = Tournament.rounds[round]
        start(MatchConfig(mode: .tournament(round), format: .singles, terrain: r.terrain, target: Tournament.target,
                          playerSet: progress.selected, seed: newSeed()))
    }

    func start(_ config: MatchConfig) {
        clearSavedMatch()
        resumeSnapshot = nil
        activeMatch = config
    }

    func resume() {
        guard let s = savedMatch else { return }
        resumeSnapshot = s
        activeMatch = s.config
    }

    // MARK: Review

    var appVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0" }

    /// True once per version, after a win; marks it as asked.
    func takeReviewRequest() -> Bool {
        guard !uiTesting, progress.shouldAskForReview(version: appVersion) else { return false }
        progress.reviewAskedIn = appVersion
        saveProgress()
        return true
    }

    func goHome() {
        activeMatch = nil
        path = []
    }
}
