import Foundation

/// The living background of the home screen: a quiet head of boules, and now and then
/// a boule rolling slowly in towards the jack.
@MainActor
final class ShowcaseDriver: SceneSource {
    private(set) var world: World
    let circle = Vec2(0, Piste.circleY)
    let cameraFocus: CameraFocus = .showcase
    let aimPreview: AimPreview? = nil
    let scoringIDs: [Int] = []
    let measureIDs: [Int] = []
    let measureProgress = 0.0
    let rings: GroundRings? = nil
    let targetID: Int? = nil
    let marks: [Vec2] = []
    let showCircle = false
    var playerSet: BouleSet
    let rivalSet: BouleSet
    var holderID: Int?
    var animate = true

    private var wait = 2.5
    private var throwsDone = 0
    private var rng = SeededRandom(seed: UInt64.random(in: 1...999_999))
    private var accumulator = 0.0
    private var effects: [SceneEffect] = []

    init(terrain: TerrainKind, set: BouleSet) {
        playerSet = set
        rivalSet = set.rivalSet
        world = World(field: TerrainField(kind: terrain, seed: 3), seed: 3)
        setUp()
    }

    private func setUp() {
        world.bodies.removeAll()
        world.place(.jack, at: Vec2(0.15, 9.4))
        world.place(.boule(.b), at: Vec2(0.32, 9.15))
        world.place(.boule(.a), at: Vec2(-0.1, 9.62))
        world.place(.boule(.b), at: Vec2(-0.45, 8.8))
        throwsDone = 0
        updateHolder()
    }

    private func updateHolder() {
        let s = Standing(world: world)
        if let h = s.holder, let jack = world.liveJack {
            holderID = world.liveBoules(h).min { $0.ground.distance(to: jack.ground) < $1.ground.distance(to: jack.ground) }?.id
        } else {
            holderID = nil
        }
    }

    func tick(_ dt: Double) {
        guard animate else { return }
        if world.isSettled {
            wait -= dt
            if wait <= 0 {
                wait = rng.range(5, 8)
                if throwsDone >= 4 { setUp() }
                // A gentle roll from the side, towards the head.
                let team: Team = throwsDone % 2 == 0 ? .a : .b
                let target = Vec2(rng.range(-0.3, 0.4), rng.range(9.1, 9.7))
                let from = Vec2(rng.range(-0.6, 0.6), 5.5)
                let input = Rival.calibrate(field: world.field, circle: from, kind: .boule(team),
                                            style: .roll, target: target, passes: 0, seed: 1)
                world.launch(.boule(team), from: from, input: input)
                throwsDone += 1
            } else {
                return
            }
        }
        accumulator += dt
        var events: [PhysicsEvent] = []
        while accumulator >= World.dt {
            world.step(&events)
            accumulator -= World.dt
        }
        for e in events {
            if case let .landed(_, at, impact, _) = e { effects.append(.dust(at: at, strength: impact * 0.5)) }
            if case let .hit(_, _, at, impulse, wood) = e { effects.append(.sparks(at: at, strength: impulse, wood: wood)) }
        }
        if world.isSettled { updateHolder() }
    }

    func drainEffects() -> [SceneEffect] {
        let e = effects
        effects.removeAll()
        return e
    }
}
