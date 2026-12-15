import SwiftUI
import Observation
import UIKit

enum MatchMode: Codable, Equatable, Hashable {
    case versus(RivalLevel)
    case twoPlayers
    case tournament(Int)
    case training(Workshop)
    case daily(String)
    case lesson(Lesson)

    var isMatch: Bool {
        switch self {
        case .versus, .twoPlayers, .tournament: return true
        case .training, .daily, .lesson: return false
        }
    }

    var lesson: Lesson? {
        if case let .lesson(l) = self { return l }
        return nil
    }
}

struct MatchConfig: Identifiable, Codable, Equatable, Hashable {
    var id = UUID()
    var mode: MatchMode
    var format: MatchFormat
    var terrain: TerrainKind
    var target: Int
    var playerSet: BouleSet
    var seed: UInt64
    /// Who plays against you in a `versus` match. Nil in matches saved before there was a choice.
    var rival: RivalPersona? = nil

    /// The same game again, with a new seed.
    func again() -> MatchConfig {
        var c = self
        c.id = UUID()
        c.seed = UInt64.random(in: 1...UInt64.max)
        return c
    }
}

struct MatchStats: Codable, Equatable {
    var ends = 0
    var endsWon = 0
    var biggestEnd = 0
    var carreaux = 0
}

struct TrainingState: Codable, Equatable {
    var throwIndex = 0
    var points = 0
    var carreaux = 0
}

struct DailyState: Codable, Equatable {
    var remaining: Int
}

/// A match left half-way, saved at the start of a turn.
struct MatchSnapshot: Codable {
    var config: MatchConfig
    var rules: MatchRules
    var world: World
    var stats: MatchStats
    var training: TrainingState?
    var daily: DailyState?
    var lastHumanTeam: Team?
    var seedCounter: UInt64
    var style: ThrowStyle
}

struct Banner: Equatable, Identifiable {
    enum Kind { case info, good, bad, big }
    let id = UUID()
    var text: String
    var kind: Kind = .info
}

struct MatchResult: Equatable {
    var title: String
    var subtitle: String
    var won: Bool
    var fanny = false
    var score: [Int]?
    var stats: [(String, String)]
    var stars: Int?
    var newSets: [BouleSet]
    var nextRound: Int?
    var nextLesson: Lesson?

    static func == (a: MatchResult, b: MatchResult) -> Bool {
        a.title == b.title && a.subtitle == b.subtitle && a.won == b.won && a.score == b.score && a.newSets == b.newSets
    }
}

enum MatchPhase: Equatable {
    case starting
    case toss(Team)
    case aiming(Team, jack: Bool)
    case flying
    case settling
    /// The last throw again, in slow motion.
    case replaying
    case measuring
    case endSummary
    case passDevice(Team)
    case finished
}

/// Runs a match, a training round or the Play of the Day: turns, throws, physics, the rival and the score.
@MainActor
@Observable
final class MatchController: SceneSource {
    let config: MatchConfig
    @ObservationIgnored unowned let app: AppModel

    // Shown by the HUD.
    private(set) var rules: MatchRules
    private(set) var phase: MatchPhase = .starting
    var style: ThrowStyle = .halfLob
    private(set) var banner: Banner?
    private(set) var thinking = false
    private(set) var displayScore = [0, 0]
    private(set) var holder: Team?
    private(set) var stats = MatchStats()
    private(set) var training: TrainingState?
    private(set) var daily: DailyState?
    private(set) var result: MatchResult?
    private(set) var carreauID = 0
    private(set) var aiming = false
    private(set) var power = 0.0
    var paused = false
    var showTopView = false

    // Read by the scene every frame.
    @ObservationIgnored private(set) var world: World
    @ObservationIgnored private(set) var cameraFocus: CameraFocus = .aim(circle: Vec2(0, Piste.circleY), look: Vec2(0, 8.5))
    @ObservationIgnored private(set) var holderID: Int?
    @ObservationIgnored private(set) var scoringIDs: [Int] = []
    @ObservationIgnored private(set) var measureIDs: [Int] = []
    @ObservationIgnored private(set) var measureProgress = 0.0
    @ObservationIgnored private(set) var marks: [Vec2] = []
    @ObservationIgnored private var effects: [SceneEffect] = []
    @ObservationIgnored private var ghost: AimPreview?

    @ObservationIgnored private var dragTranslation = CGSize.zero
    @ObservationIgnored private var dragViewSize = CGSize(width: 390, height: 844)
    @ObservationIgnored private var lastPullStep = 0
    @ObservationIgnored private var clock = 0.0
    @ObservationIgnored private var accumulator = 0.0
    @ObservationIgnored private var timeScale = 1.0
    @ObservationIgnored private var slowUntil = 0.0
    @ObservationIgnored private var throwStart = 0.0
    @ObservationIgnored private var thrownID: Int?
    @ObservationIgnored private var throwTeam: Team = .a
    @ObservationIgnored private var throwIsJack = false
    @ObservationIgnored private var carreauSeen = false
    @ObservationIgnored private var holderBefore: Team?
    // The throw is replayed by running the same physics again from its first instant.
    @ObservationIgnored private var replayStart: World?
    @ObservationIgnored private var replayFinal: World?
    @ObservationIgnored private var replayKey = 0.0
    @ObservationIgnored private var firstHit: (time: Double, at: Vec2)?
    @ObservationIgnored private var lastHumanTeam: Team? = .a
    @ObservationIgnored private var seedCounter: UInt64 = 1
    @ObservationIgnored private var flow: Task<Void, Never>?
    @ObservationIgnored private var bannerTask: Task<Void, Never>?
    @ObservationIgnored private let dailyPlay: DailyPlay?
    @ObservationIgnored private let field: TerrainField
    @ObservationIgnored private var resumed = false
    @ObservationIgnored var reduceMotion = false

    init(config: MatchConfig, app: AppModel, snapshot: MatchSnapshot? = nil) {
        self.config = config
        self.app = app
        switch config.mode {
        case let .daily(day):
            let play = DailyPlay(day: day)
            dailyPlay = play
            field = play.field
        case let .training(w):
            dailyPlay = nil
            field = TerrainField(kind: w.terrain, seed: config.seed)
        case let .lesson(l):
            dailyPlay = nil
            field = TerrainField(kind: l.terrain, seed: config.seed)
        default:
            dailyPlay = nil
            field = TerrainField(kind: config.terrain, seed: config.seed)
        }
        var r = MatchRules(format: config.format, target: config.target, firstJack: .a)
        var w = World(field: field, seed: config.seed)
        switch config.mode {
        case let .training(workshop):
            w = workshop.makeWorld(throwIndex: 0, seed: config.seed)
            r.markJackPlaced()
            training = TrainingState()
            style = workshop.suggestedStyle
        case let .lesson(lesson):
            w = lesson.makeWorld(attempt: 0, seed: config.seed)
            r.markJackPlaced()
            training = TrainingState()
            style = lesson.style
        case .daily:
            if let play = dailyPlay {
                w = play.makeWorld()
                daily = DailyState(remaining: play.inHand)
            }
            r.markJackPlaced()
        default:
            break
        }
        rules = r
        world = w
        if let s = snapshot, s.config.id == config.id {
            rules = s.rules
            world = s.world
            stats = s.stats
            training = s.training
            daily = s.daily
            lastHumanTeam = s.lastHumanTeam
            seedCounter = s.seedCounter
            style = s.style
            displayScore = s.rules.score
            resumed = true
        }
    }

    var terrain: TerrainKind { field.kind }
    var fieldForScene: TerrainField { field }

    // MARK: Lifecycle

    func start() {
        guard flow == nil else { return }
        flow = Task { [weak self] in
            guard let self else { return }
            if self.resumed || !self.config.mode.isMatch {
                await self.nextTurn()
            } else {
                await self.toss()
            }
        }
    }

    func stop() {
        flow?.cancel()
        flow = nil
        bannerTask?.cancel()
        SoundEngine.shared.setRoll(speed: 0, terrain: terrain)
    }

    // MARK: Names

    func name(_ team: Team) -> String {
        switch config.mode {
        case .twoPlayers:
            return app.t(team == .a ? .player1 : .player2)
        case .versus:
            return team == .a ? app.t(.you) : rivalPersona?.name ?? app.t(.opponent)
        case let .tournament(round):
            return team == .a ? app.t(.you) : Tournament.rounds[round].rival.name
        case .daily:
            return team == .a ? app.t(.you) : app.t(.opponent)
        case .training, .lesson:
            return app.t(.you)
        }
    }

    /// The player against the rival, or alone: messages speak to them directly.
    func isYou(_ team: Team) -> Bool {
        team == .a && config.mode != .twoPlayers
    }

    func holdsText(_ team: Team) -> String {
        isYou(team) ? app.t(.youHoldPoint) : app.t(.holdsPoint, name(team))
    }

    func startsText(_ team: Team) -> String {
        isYou(team) ? app.t(.youStart) : app.t(.tossStarts, name(team))
    }

    var rivalPersona: RivalPersona? {
        switch config.mode {
        case let .versus(level): return config.rival ?? .forLevel(level)
        case let .tournament(round): return Tournament.rounds[round].rival
        default: return nil
        }
    }

    var rivalLevel: RivalLevel {
        rivalPersona?.level ?? .club
    }

    func isHuman(_ team: Team) -> Bool {
        team == .a || config.mode == .twoPlayers
    }

    var playerSet: BouleSet { config.playerSet }
    var rivalSet: BouleSet { config.playerSet.rivalSet }
    var circle: Vec2 { rules.end.circle }
    var showCircle: Bool { true }

    /// Boules still in hand.
    func remaining(_ team: Team) -> Int {
        if let daily { return team == .a ? daily.remaining : 0 }
        if let training, case let .training(w) = config.mode { return team == .a ? w.throwsPerRound - training.throwIndex : 0 }
        if let training, config.mode.lesson != nil { return team == .a ? Lesson.attempts - training.throwIndex : 0 }
        return rules.remaining(team)
    }

    var totalBoules: Int {
        if let play = dailyPlay { return play.inHand }
        if case let .training(w) = config.mode { return w.throwsPerRound }
        if config.mode.lesson != nil { return Lesson.attempts }
        return rules.format.boulesPerTeam
    }

    var humanAiming: Bool {
        if case let .aiming(team, _) = phase, isHuman(team), !thinking { return true }
        return false
    }

    var aimingJack: Bool {
        if case let .aiming(_, jack) = phase { return jack }
        return false
    }

    var turnTeam: Team? {
        switch phase {
        case let .aiming(t, _), let .passDevice(t): return t
        case .flying, .settling: return throwTeam
        default: return nil
        }
    }

    // MARK: Scene source

    var aimPreview: AimPreview? {
        if let ghost { return ghost }
        guard humanAiming, aiming, power > 0.02, !paused else { return nil }
        return AimPreview(circle: circle, input: currentInput(withWobble: true), isJack: aimingJack, line: app.settings.aimLine)
    }

    var rings: GroundRings? {
        let pointing: Bool
        switch config.mode {
        case .training(.pointing), .lesson(.roll), .lesson(.halfLob), .lesson(.highLob): pointing = true
        default: pointing = false
        }
        guard pointing, let jack = world.liveJack else { return nil }
        let base = Material.jackRadius + Material.bouleRadius
        return GroundRings(center: jack.ground, radii: [base + 0.05, base + 0.15, base + 0.30])
    }

    var targetID: Int? {
        switch config.mode {
        case .training(.shooting), .training(.carreau), .lesson(.shot):
            return world.bodies.first { $0.kind == .boule(.b) }?.id
        default:
            return nil
        }
    }

    func drainEffects() -> [SceneEffect] {
        let e = effects
        effects.removeAll()
        return e
    }

    func tick(_ dt: Double) {
        guard !paused else { return }
        clock += dt
        if phase == .measuring {
            measureProgress = min(1, measureProgress + dt / 1.3)
        }
        if phase == .replaying {
            stepReplay(dt)
            return
        }
        guard phase == .flying else { return }
        if slowUntil > 0 && clock > slowUntil {
            slowUntil = 0
            timeScale = 1
        }
        accumulator += dt * timeScale
        var events: [PhysicsEvent] = []
        var steps = 0
        while accumulator >= World.dt && steps < 40 {
            world.step(&events)
            accumulator -= World.dt
            steps += 1
        }
        handle(events)
        if world.isSettled || world.time - throwStart > 30 {
            if !world.isSettled { world.runToRest(maxTime: 0.01) }
            phase = .settling
            flow = Task { [weak self] in await self?.afterSettle() }
        }
    }

    private func handle(_ events: [PhysicsEvent]) {
        for e in events {
            switch e {
            case let .landed(id, at, impact, first):
                SoundEngine.shared.play(.land(terrain, strength: impact))
                effects.append(.dust(at: at, strength: impact))
                if first { marks.append(at) }
                if id == thrownID && impact > 2.5 && isHuman(throwTeam) {
                    Haptics.shared.play(.impact(min(1, impact / 8)))
                }
            case let .hit(_, _, at, impulse, wood):
                if firstHit == nil { firstHit = (world.time, at.ground) }
                SoundEngine.shared.play(wood ? .wood(strength: impulse) : .steel(strength: impulse))
                effects.append(.sparks(at: at, strength: impulse, wood: wood))
                Haptics.shared.play(.impact(min(1, impulse / (wood ? 0.15 : 3))))
                if impulse > 2.4 { effects.append(.shake(min(1, impulse / 6))) }
                if !carreauSeen, !wood, let t = world.trace, t.hitInFlight, t.firstHitID != nil,
                   let target = world.body(t.firstHitID!), target.kind.team == throwTeam.other {
                    carreauSeen = true
                    if !reduceMotion {
                        timeScale = 0.28
                        slowUntil = clock + 0.5
                    }
                }
            case let .dead(id, _):
                SoundEngine.shared.play(.dead)
                if id == 0 { effects.append(.shake(0.2)) }
            }
        }
    }

    // MARK: Aiming

    func beginAim() {
        guard humanAiming else { return }
        aiming = true
        power = 0
        lastPullStep = 0
        dragTranslation = .zero
        Haptics.shared.prepare()
    }

    func updateAim(translation: CGSize, viewSize: CGSize) {
        guard aiming else { return }
        dragTranslation = translation
        dragViewSize = viewSize
        let p = clamp(Double(translation.height) / Double(viewSize.height * 0.34) * app.settings.sensitivity, 0, 1)
        power = p
        let step = Int(p * 10)
        if step != lastPullStep {
            if step > lastPullStep {
                Haptics.shared.pull(p)
                SoundEngine.shared.play(.pull(step: step))
            }
            lastPullStep = step
        }
    }

    func cancelAim() {
        aiming = false
        power = 0
    }

    /// Lets go. A sideways flick adds a little side spin; a pull still moving back adds backspin.
    func releaseAim(velocity: CGSize) {
        guard aiming, humanAiming else { return }
        aiming = false
        guard power > 0.04, case let .aiming(team, jack) = phase else {
            power = 0
            return
        }
        var input = currentInput(withWobble: true)
        input.sideSpin = clamp(-Double(velocity.width) / 1600, -1, 1)
        input.backSpin = clamp((Double(velocity.height) - 350) / 1800, 0, 0.8)
        power = 0
        launch(team: team, input: input, jack: jack)
    }

    /// For VoiceOver: a throw with a given power and aim, without a drag.
    func accessibleThrow(power p: Double, lateral: Double) {
        guard humanAiming, case let .aiming(team, jack) = phase else { return }
        power = p
        let input = currentInput(withWobble: false, lateralOverride: lateral)
        power = 0
        launch(team: team, input: input, jack: jack)
    }

    private var throwStyleNow: ThrowStyle {
        aimingJack && style == .shot ? .halfLob : style
    }

    private func baseHeading() -> Double {
        if aimingJack { return 0 }
        guard let jack = world.liveJack else { return 0 }
        return (jack.ground - circle).heading
    }

    private func currentInput(withWobble: Bool, lateralOverride: Double? = nil) -> ThrowInput {
        let s = throwStyleNow
        let lateral = lateralOverride ?? (-Double(dragTranslation.width) / Double(max(dragViewSize.width, 1)) * 0.42)
        var heading = baseHeading() + lateral
        var distance = s.reach.lowerBound + power * (s.reach.upperBound - s.reach.lowerBound)
        if withWobble && !reduceMotion {
            // A human hand: a slow small sway, larger at full power.
            let amp = (0.12 + 1.15 * power * power) * .pi / 180
            let sway = (sin(clock * 1.7) + 0.55 * sin(clock * 2.9 + 1.3)) / 1.55
            heading += amp * sway
            distance *= 1 + 0.012 * power * sin(clock * 2.3 + 0.4)
        }
        return ThrowInput(style: s, heading: heading, distance: distance)
    }

    private func launch(team: Team, input: ThrowInput, jack: Bool) {
        let kind: BodyKind = jack ? .jack : .boule(team)
        thrownID = world.launch(kind, from: circle, input: input)
        throwTeam = team
        throwIsJack = jack
        carreauSeen = false
        throwStart = world.time
        replayStart = world
        firstHit = nil
        holderBefore = holder
        accumulator = 0
        holderID = nil
        ghost = nil
        phase = .flying
        cameraFocus = .follow(id: thrownID ?? 0)
        SoundEngine.shared.play(.release(power: input.distance / input.style.reach.upperBound))
        SoundEngine.shared.play(.whoosh)
        if isHuman(team) { Haptics.shared.play(.medium) }
    }

    // MARK: Flow

    private func sleep(_ seconds: Double) async {
        var left = seconds
        while left > 0 && !Task.isCancelled {
            let chunk = min(left, 0.1)
            try? await Task.sleep(for: .seconds(chunk))
            if !paused { left -= chunk }
        }
    }

    private func nextSeed() -> UInt64 {
        seedCounter += 1
        return SeededRandom.seed(config.seed, seedCounter)
    }

    func show(_ text: String, kind: Banner.Kind = .info, for seconds: Double = 2.2) {
        let b = Banner(text: text, kind: kind)
        banner = b
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, self.banner?.id == b.id else { return }
            self.banner = nil
        }
    }

    private func toss() async {
        var rng = SeededRandom(seed: SeededRandom.seed(config.seed, 1))
        let first: Team = rng.chance(0.5) ? .a : .b
        rules.end.jackThrower = first
        phase = .toss(first)
        SoundEngine.shared.play(.coin)
        await sleep(2.3)
        guard !Task.isCancelled else { return }
        show(startsText(first), kind: .info, for: 1.8)
        await sleep(0.6)
        await nextTurn()
    }

    private func nextTurn() async {
        guard !Task.isCancelled else { return }
        updateHolder()
        switch config.mode {
        case .training, .daily, .lesson:
            if remaining(.a) > 0 {
                await beginTurn(.a, jack: false)
            } else {
                await finishSolo()
            }
            return
        default:
            break
        }
        if !rules.end.jackPlaced, let t = rules.jackTurn {
            await beginTurn(t, jack: true)
        } else if world.liveJack == nil {
            await endOfEnd()
        } else if let t = rules.nextThrower(world: world) {
            await beginTurn(t, jack: false)
        } else {
            await endOfEnd()
        }
    }

    private func beginTurn(_ team: Team, jack: Bool) async {
        let look = jack ? Vec2(circle.x, circle.y + 8) : (world.liveJack?.ground ?? Vec2(0, 8.5))
        cameraFocus = .aim(circle: circle, look: look)
        save()
        if isHuman(team) {
            if config.mode == .twoPlayers, let last = lastHumanTeam, last != team {
                phase = .passDevice(team)
                return
            }
            lastHumanTeam = team
            phase = .aiming(team, jack: jack)
            if jack && style == .shot { style = .halfLob }
            if let lesson = config.mode.lesson { style = lesson.style }
            announceTurn(team)
        } else {
            phase = .aiming(team, jack: jack)
            thinking = true
            await rivalTurn(team, jack: jack)
        }
    }

    /// Two players: the device has been handed over.
    func confirmPass() {
        guard case let .passDevice(team) = phase else { return }
        lastHumanTeam = team
        phase = .aiming(team, jack: !rules.end.jackPlaced)
        announceTurn(team)
    }

    private func rivalTurn(_ team: Team, jack: Bool) async {
        let started = clock
        let w = world
        let r = rules
        let level = rivalLevel
        let mood = rivalPersona?.temperament ?? Temperament()
        let seed = nextSeed()
        let field = self.field
        let circle = self.circle
        let plan: ThrowInput = await Task.detached(priority: .userInitiated) {
            if jack {
                return Rival.jackThrow(field: field, circle: circle, level: level, mood: mood, seed: seed)
            }
            return Rival.plan(world: w, rules: r, team: team, level: level, mood: mood, seed: seed).input
        }.value
        guard !Task.isCancelled else { return }
        var rng = SeededRandom(seed: SeededRandom.seed(seed, 99))
        let thrown = Rival.execute(plan, level: level, rng: &rng)
        let think = 0.8 + rng.unit() * 0.8
        let waited = clock - started
        if waited < think { await sleep(think - waited) }
        guard !Task.isCancelled else { return }
        ghost = AimPreview(circle: circle, input: plan, isJack: jack, line: .off, ghost: true)
        await sleep(0.45)
        guard !Task.isCancelled else { return }
        thinking = false
        launch(team: team, input: thrown, jack: jack)
    }

    private func afterSettle() async {
        timeScale = 1
        slowUntil = 0
        SoundEngine.shared.setRoll(speed: 0, terrain: terrain)
        cameraFocus = .jack
        if throwIsJack {
            await jackSettled()
            return
        }
        let carreau = world.lastThrowWasCarreau
        if let id = thrownID, let b = world.body(id), !b.alive {
            show(app.t(.deadBoule), kind: .bad, for: 1.4)
        }
        if carreau {
            celebrateCarreau()
            if throwTeam == .a { stats.carreaux += 1 }
        }
        switch config.mode {
        case let .training(workshop):
            await trainingThrowDone(workshop, carreau: carreau)
        case let .lesson(lesson):
            await lessonThrowDone(lesson, carreau: carreau)
        case .daily:
            if var d = daily {
                d.remaining -= 1
                daily = d
            }
            updateHolder()
            await sleep(carreau ? 1.8 : 1.1)
            if carreau || (remaining(.a) == 0 && dailyPlay?.isAchieved(world) == true) { await playReplay() }
            await nextTurn()
        default:
            rules.recordBoule(by: throwTeam, world: world)
            updateHolder()
            if let holder, !carreau {
                Haptics.shared.play(.selection)
                var text = holdsText(holder)
                if let cm = thrownGapCentimetres() { text = "\(app.t(.landedAt, cm)) · \(text)" }
                show(text, kind: holder == .a || config.mode == .twoPlayers ? .good : .info, for: 1.8)
            }
            await sleep(carreau ? 1.8 : 1.1)
            if (carreau && isHuman(throwTeam)) || decidedTheMatch { await playReplay() }
            await nextTurn()
        }
    }

    // MARK: Replay

    /// The boule just thrown took the point, was the last one, and the end it closes wins the match.
    private var decidedTheMatch: Bool {
        guard rules.nextThrower(world: world) == nil, holderBefore != throwTeam,
              case let .points(team, n) = rules.outcome(world: world), team == throwTeam else { return false }
        return rules.score[team.rawValue] + n >= rules.target
    }

    private func playReplay() async {
        guard app.settings.replays, !reduceMotion, !UIAccessibility.isVoiceOverRunning, !Task.isCancelled,
              var w = replayStart, let id = thrownID else { return }
        replayFinal = world
        replayKey = firstHit?.time ?? max(throwStart, world.time - 0.6)
        let at = firstHit?.at ?? world.body(id)?.ground ?? w.liveJack?.ground ?? circle
        var skipped: [PhysicsEvent] = []
        while w.time < replayKey - 0.45 && !w.isSettled { w.step(&skipped) }
        banner = nil
        showTopView = false
        holderID = nil
        accumulator = 0
        world = w
        cameraFocus = .replay(at: at)
        phase = .replaying
        while phase == .replaying && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(40))
        }
        if let final = replayFinal { world = final }
        replayFinal = nil
        guard !Task.isCancelled else { return }
        phase = .settling
        cameraFocus = .jack
        updateHolder()
    }

    private func stepReplay(_ dt: Double) {
        accumulator += dt * (world.time < replayKey + 0.35 ? 0.25 : 0.8)
        var events: [PhysicsEvent] = []
        while accumulator >= World.dt {
            world.step(&events)
            accumulator -= World.dt
        }
        for case let .hit(_, _, at, impulse, wood) in events {
            SoundEngine.shared.play(wood ? .wood(strength: impulse) : .steel(strength: impulse))
            effects.append(.sparks(at: at, strength: impulse, wood: wood))
        }
        if world.isSettled || world.time > replayKey + 1.4 { phase = .settling }
    }

    func skipReplay() {
        if phase == .replaying { phase = .settling }
    }

    #if DEBUG
    /// A shot straight at the rival's closest boule, for screenshots and interface tests.
    func demoShot() {
        guard humanAiming, let jack = world.liveJack,
              let target = world.liveBoules(.b).min(by: { $0.ground.distance(to: jack.ground) < $1.ground.distance(to: jack.ground) }) else { return }
        let (heading, distance) = Launch.aim(at: target.ground, from: circle, style: .shot)
        launch(team: .a, input: ThrowInput(style: .shot, heading: heading, distance: distance), jack: false)
    }
    #endif

    /// How far the boule just thrown stopped from the jack, edge to edge.
    private func thrownGapCentimetres() -> Int? {
        guard let id = thrownID, let b = world.body(id), b.alive, let jack = world.liveJack else { return nil }
        let gap = max(0, b.ground.distance(to: jack.ground) - b.radius - jack.radius)
        return Int((gap * 100).rounded())
    }

    private func celebrateCarreau() {
        carreauID += 1
        effects.append(.flash)
        if let id = thrownID, let b = world.body(id) { effects.append(.carreau(at: b.ground)) }
        effects.append(.shake(0.6))
        SoundEngine.shared.play(.carreau)
        Haptics.shared.play(.heavy)
        show(app.t(.carreau), kind: .big, for: 1.8)
    }

    private func jackSettled() async {
        let pos = world.liveJack?.ground
        if rules.recordJack(at: pos) {
            await sleep(0.5)
        } else {
            world.bodies.removeAll { $0.kind.isJack }
            show(app.t(.jackInvalid), kind: .bad, for: 2)
            await sleep(1.6)
            if rules.jackMustBePlaced {
                world.place(.jack, at: Jack.placed(circle: circle))
                rules.markJackPlaced()
                show(app.t(.jackPlaced), kind: .info, for: 1.6)
                await sleep(1.2)
            }
        }
        marks.removeAll()
        await nextTurn()
    }

    private func updateHolder() {
        let standing = Standing(world: world)
        holder = standing.holder
        if let h = standing.holder, let jack = world.liveJack {
            holderID = world.liveBoules(h).min { $0.ground.distance(to: jack.ground) < $1.ground.distance(to: jack.ground) }?.id
        } else {
            holderID = nil
        }
    }

    private func endOfEnd() async {
        updateHolder()
        holderID = nil
        let outcome = rules.outcome(world: world)
        let jackAlive = world.liveJack != nil
        // A close call brings out the tape.
        if jackAlive, let jack = world.liveJack {
            let a = world.liveBoules(.a).min { $0.ground.distance(to: jack.ground) < $1.ground.distance(to: jack.ground) }
            let b = world.liveBoules(.b).min { $0.ground.distance(to: jack.ground) < $1.ground.distance(to: jack.ground) }
            if let a, let b, abs(a.ground.distance(to: jack.ground) - b.ground.distance(to: jack.ground)) < 0.045 {
                measureIDs = [a.id, b.id]
                measureProgress = 0
                cameraFocus = .measure
                phase = .measuring
                await sleep(2.6)
                measureIDs = []
            }
        }
        cameraFocus = .overview
        phase = .endSummary
        await sleep(0.4)
        switch outcome {
        case .void:
            show(jackAlive ? app.t(.voidEnd) : app.t(.jackDeadVoid), kind: .info)
        case let .points(team, n):
            if jackAlive {
                for id in rules.scoringBoules(world: world) {
                    guard !Task.isCancelled else { return }
                    await sleep(0.5)
                    scoringIDs.append(id)
                    effects.append(.score(id: id))
                    displayScore[team.rawValue] += 1
                    SoundEngine.shared.play(.scoreTick)
                    Haptics.shared.play(.light)
                }
                show(isYou(team) ? app.t(.youScore, n) : app.t(.endScores, name(team), n), kind: team == .a || config.mode == .twoPlayers ? .good : .bad)
            } else {
                displayScore[team.rawValue] += n
                show(isYou(team) ? app.t(.jackDeadYouScore, n) : app.t(.jackDeadPoints, name(team), n), kind: team == .a ? .good : .bad)
            }
            SoundEngine.shared.play(.point)
            if team == .a {
                stats.endsWon += 1
                stats.biggestEnd = max(stats.biggestEnd, n)
            }
        }
        stats.ends += 1
        await sleep(1.8)
        guard !Task.isCancelled else { return }
        rules.finishEnd(outcome, jackAt: world.liveJack?.ground)
        displayScore = rules.score
        scoringIDs = []
        marks = []
        if rules.isOver {
            await finishMatch()
        } else {
            world = World(field: field, seed: nextSeed())
            await nextTurn()
        }
    }

    private func trainingThrowDone(_ workshop: Workshop, carreau: Bool) async {
        guard var t = training, let id = thrownID else { return }
        let pts = workshop.points(world: world, thrownID: id, throwIndex: t.throwIndex)
        t.points += pts
        if carreau { t.carreaux += 1 }
        t.throwIndex += 1
        training = t
        if pts > 0 {
            SoundEngine.shared.play(.point)
            show("+\(pts)", kind: .good, for: 1.2)
        } else if !carreau {
            show("0", kind: .bad, for: 1.0)
        }
        await sleep(1.5)
        guard !Task.isCancelled else { return }
        if t.throwIndex < workshop.throwsPerRound {
            world = workshop.makeWorld(throwIndex: t.throwIndex, seed: config.seed)
            marks = []
        }
        await nextTurn()
    }

    private func lessonThrowDone(_ lesson: Lesson, carreau: Bool) async {
        guard var t = training, let id = thrownID else { return }
        let grade = lesson.grade(world: world, thrownID: id, attempt: t.throwIndex)
        t.points += grade.points
        if carreau { t.carreaux += 1 }
        t.throwIndex += 1
        training = t
        if carreau { await sleep(1.6) }
        if grade.points > 0 { SoundEngine.shared.play(.point) }
        show(verdictText(grade), kind: grade.points >= 2 ? .good : grade.points == 1 ? .info : .bad, for: 2.4)
        await sleep(2.3)
        guard !Task.isCancelled else { return }
        if t.throwIndex < Lesson.attempts {
            world = lesson.makeWorld(attempt: t.throwIndex, seed: config.seed)
            marks = []
        }
        await nextTurn()
    }

    /// What went right or wrong with an attempt, in a line.
    func verdictText(_ g: LessonGrade) -> String {
        switch g.verdict {
        case let .close(cm): return app.t(.verdictClose, cm, g.points)
        case let .short(cm): return app.t(.verdictShort, cm)
        case let .long(cm): return app.t(.verdictLong, cm)
        case let .left(cm): return app.t(.verdictLeft, cm)
        case let .right(cm): return app.t(.verdictRight, cm)
        case .dead: return app.t(.verdictDead)
        case .hitGuard: return app.t(.verdictHitGuard)
        case .missed: return app.t(.verdictMissed)
        case .rafle: return app.t(.verdictRafle)
        case .onTheFly: return app.t(.verdictOnTheFly)
        case .carreau: return app.t(.verdictCarreau)
        }
    }

    private func finishSolo() async {
        phase = .finished
        app.clearSavedMatch()
        switch config.mode {
        case let .training(workshop):
            let t = training ?? TrainingState()
            let new = app.recordTraining(workshop, points: t.points, carreaux: t.carreaux)
            let stars = workshop.stars(for: t.points)
            result = MatchResult(title: app.t(.workshopDone), subtitle: app.t(workshop.nameKey),
                                 won: stars > 0, stats: [(app.t(.points), "\(t.points) / \(workshop.maxPoints)")],
                                 stars: stars, newSets: new)
            SoundEngine.shared.play(stars > 0 ? .win : .lose)
        case let .lesson(lesson):
            let t = training ?? TrainingState()
            let new = app.recordLesson(lesson, points: t.points, carreaux: t.carreaux)
            let stars = Lesson.stars(for: t.points)
            let all = Lesson.allCases
            let next = all.firstIndex(of: lesson).flatMap { $0 + 1 < all.count ? all[$0 + 1] : nil }
            result = MatchResult(title: app.t(.lessonDone), subtitle: app.t(lesson.style.nameKey),
                                 won: stars > 0, stats: [(app.t(.points), "\(t.points) / \(Lesson.maxPoints)")],
                                 stars: stars, newSets: new, nextLesson: stars > 0 ? next : nil)
            SoundEngine.shared.play(stars > 0 ? .win : .lose)
            if stars == 3 { Haptics.shared.play(.success) }
        case let .daily(day):
            let ok = dailyPlay?.isAchieved(world) ?? false
            let new = app.recordDaily(day: day, achieved: ok, carreaux: stats.carreaux)
            result = MatchResult(title: app.t(ok ? .dailySuccess : .dailyFail),
                                 subtitle: app.t(dailyPlay?.objective == .scoreTwo ? .scoreTwo : .takePoint),
                                 won: ok, stats: [(app.t(.recBestStreak), "\(app.progress.records.bestDayStreak)")],
                                 newSets: new)
            SoundEngine.shared.play(ok ? .win : .lose)
            if ok { Haptics.shared.play(.success) }
        default:
            break
        }
    }

    private func finishMatch() async {
        phase = .finished
        app.clearSavedMatch()
        let winner = rules.winner ?? .a
        let fanny = rules.isFanny
        var newSets: [BouleSet] = []
        var nextRound: Int?
        switch config.mode {
        case let .versus(level):
            // A single end is too short to count as beating the Champion.
            newSets = app.record(MatchSummary(kind: .match(config.target >= 7 ? level : nil), won: winner == .a, endsWon: stats.endsWon,
                                              biggestEnd: stats.biggestEnd, carreaux: stats.carreaux, fanny: fanny && winner == .a))
        case let .tournament(round):
            newSets = app.record(MatchSummary(kind: .tournament(round: round), won: winner == .a, endsWon: stats.endsWon,
                                              biggestEnd: stats.biggestEnd, carreaux: stats.carreaux, fanny: fanny && winner == .a))
            if winner == .a && round + 1 < Tournament.rounds.count { nextRound = round + 1 }
        default:
            break
        }
        let won = config.mode == .twoPlayers || winner == .a
        var title = config.mode == .twoPlayers ? app.t(.winnerIs, name(winner)) : app.t(winner == .a ? .victory : .defeat)
        var subtitle = "\(rules.score[0]) – \(rules.score[1])"
        if case let .tournament(round) = config.mode {
            if winner == .a && round + 1 == Tournament.rounds.count {
                title = app.t(.cupWon)
                subtitle = app.t(.cupNote)
            } else if winner != .a {
                subtitle = app.t(.eliminated)
            }
        }
        if fanny { title = app.t(.fanny) }
        result = MatchResult(title: title, subtitle: subtitle, won: won, fanny: fanny, score: rules.score,
                             stats: [(app.t(.endsPlayed), "\(stats.ends)"),
                                     (app.t(.biggestEnd), "\(stats.biggestEnd)"),
                                     (app.t(.carreaux), "\(stats.carreaux)")],
                             newSets: newSets, nextRound: nextRound)
        SoundEngine.shared.play(won ? .win : .lose)
        Haptics.shared.play(won ? .success : .warning)
    }

    // MARK: Saving

    func save() {
        // In mid-throw the save from the start of the turn stands: the boule would be left hanging, and not counted.
        guard phase != .finished, phase != .flying else { return }
        let s = MatchSnapshot(config: config, rules: rules, world: replayFinal ?? world, stats: stats, training: training, daily: daily,
                              lastHumanTeam: lastHumanTeam, seedCounter: seedCounter, style: style)
        app.saveMatch(s)
    }

    // MARK: Accessibility

    private func announceTurn(_ team: Team) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        var parts = [config.mode == .twoPlayers ? app.t(.turnOf, name(team)) : app.t(.yourTurn)]
        if let h = holder { parts.append(holdsText(h)) }
        parts.append(app.t(.boulesLeft, remaining(team)))
        UIAccessibility.post(notification: .announcement, argument: parts.joined(separator: ". "))
    }

    /// Distances for the view from above.
    func distances() -> [(Body, Double)] {
        guard let jack = world.liveJack else { return [] }
        return world.liveBoules
            .map { ($0, max(0, $0.ground.distance(to: jack.ground) - $0.radius - jack.radius)) }
            .sorted { $0.1 < $1.1 }
    }
}

extension Workshop {
    var nameKey: L10n.Key {
        switch self {
        case .pointing: return .pointing
        case .shooting: return .shooting
        case .carreau: return .carreau
        }
    }

    var noteKey: L10n.Key {
        switch self {
        case .pointing: return .pointingNote
        case .shooting: return .shootingNote
        case .carreau: return .carreauNote
        }
    }
}

extension ThrowStyle {
    var nameKey: L10n.Key {
        switch self {
        case .roll: return .roll
        case .halfLob: return .halfLob
        case .highLob: return .highLob
        case .shot: return .shot
        }
    }
}

extension RivalPersona {
    var noteKey: L10n.Key {
        switch self {
        case .joaquim: return .joaquimNote
        case .chico: return .chicoNote
        case .odete: return .odeteNote
        case .marcel: return .marcelNote
        }
    }
}

extension RivalLevel {
    var nameKey: L10n.Key {
        switch self {
        case .beginner: return .beginner
        case .club: return .club
        case .champion: return .champion
        }
    }
}

extension MatchFormat {
    var nameKey: L10n.Key {
        switch self {
        case .singles: return .singles
        case .doubles: return .doubles
        case .triples: return .triples
        }
    }

    var noteKey: L10n.Key {
        switch self {
        case .singles: return .singlesNote
        case .doubles: return .doublesNote
        case .triples: return .triplesNote
        }
    }
}
