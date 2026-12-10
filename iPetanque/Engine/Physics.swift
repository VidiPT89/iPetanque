import Foundation

enum Team: Int, Codable, CaseIterable, Sendable {
    case a = 0
    case b = 1

    var other: Team { self == .a ? .b : .a }
}

enum BodyKind: Codable, Equatable, Hashable, Sendable {
    case jack
    case boule(Team)

    var team: Team? {
        if case let .boule(t) = self { return t }
        return nil
    }

    var isJack: Bool { self == .jack }
}

/// Steel boule: 75 mm, 700 g. Wooden jack: 30 mm, 15 g.
enum Material {
    static let bouleRadius = 0.0375
    static let bouleMass = 0.7
    static let jackRadius = 0.015
    static let jackMass = 0.015
    /// Share of the closing speed kept in a collision.
    static let steelOnSteel = 0.86
    static let steelOnWood = 0.55
}

/// A boule or the jack on the terrain.
struct Body: Codable, Equatable, Identifiable, Sendable {
    var id: Int
    var kind: BodyKind
    var p: Vec3
    var v: Vec3 = .zero
    var alive = true
    var grounded = false
    var resting = false
    var sideSpin = 0.0
    var backSpin = 0.0
    /// Rolling angle so far, radians, for the grooves on screen.
    var roll = 0.0
    /// The direction it last rolled in, radians from +y.
    var rollHeading = 0.0
    var landed = false
    var firstLanding: Vec2?
    var firstLandingTime: Double?

    var radius: Double { kind.isJack ? Material.jackRadius : Material.bouleRadius }
    var mass: Double { kind.isJack ? Material.jackMass : Material.bouleMass }
    var ground: Vec2 { p.ground }
    var speed: Double { v.length }
}

enum PhysicsEvent: Equatable, Sendable {
    /// A body touched the ground after flying. `impact` is the vertical speed, m/s.
    case landed(id: Int, at: Vec2, impact: Double, first: Bool)
    /// Two bodies struck each other. `impulse` is in N·s.
    case hit(a: Int, b: Int, at: Vec3, impulse: Double, wood: Bool)
    /// A body crossed the rope.
    case dead(id: Int, at: Vec2)
}

/// What the last thrown boule did, for the carreau.
struct ThrowTrace: Codable, Equatable, Sendable {
    var id: Int
    var firstHitID: Int?
    var hitInFlight = false
    var targetBefore: Vec2?
}

/// The physics of one end: fixed step, deterministic for the same seed.
struct World: Codable, Equatable, Sendable {
    static let dt = 1.0 / 120
    static let gravity = 9.81

    var field: TerrainField
    var bodies: [Body] = []
    var rng: SeededRandom
    var time = 0.0
    var trace: ThrowTrace?
    private var nextID = 1

    init(field: TerrainField, seed: UInt64) {
        self.field = field
        rng = SeededRandom(seed: seed)
    }

    var terrain: TerrainKind { field.kind }

    // MARK: Queries

    var jack: Body? { bodies.first { $0.kind.isJack } }
    var liveJack: Body? { bodies.first { $0.kind.isJack && $0.alive } }

    func liveBoules(_ team: Team) -> [Body] {
        bodies.filter { $0.alive && $0.kind == .boule(team) }
    }

    var liveBoules: [Body] { bodies.filter { $0.alive && !$0.kind.isJack } }

    func body(_ id: Int) -> Body? { bodies.first { $0.id == id } }

    /// Every body has stopped or left the game.
    var isSettled: Bool { bodies.allSatisfy { !$0.alive || $0.resting } }

    /// Distance on the ground between a boule's centre and the jack's centre.
    func distanceToJack(_ b: Body) -> Double? {
        guard let j = liveJack else { return nil }
        return b.ground.distance(to: j.ground)
    }

    // MARK: Setup

    /// Puts a body on the ground, at rest (for situations and training).
    @discardableResult
    mutating func place(_ kind: BodyKind, at p: Vec2) -> Int {
        let r = kind.isJack ? Material.jackRadius : Material.bouleRadius
        var b = Body(id: kind.isJack ? 0 : nextID, kind: kind, p: Vec3(p, z: r))
        b.grounded = true
        b.resting = true
        b.landed = true
        if !kind.isJack { nextID += 1 }
        bodies.removeAll { $0.id == b.id }
        bodies.append(b)
        return b.id
    }

    /// Throws a new boule (or the jack) from the circle.
    @discardableResult
    mutating func launch(_ kind: BodyKind, from circle: Vec2, input: ThrowInput) -> Int {
        let r = kind.isJack ? Material.jackRadius : Material.bouleRadius
        let start = Launch.releasePoint(circle: circle, style: input.style, heading: input.heading)
        var b = Body(id: kind.isJack ? 0 : nextID, kind: kind, p: start)
        if !kind.isJack { nextID += 1 }
        b.v = Launch.velocity(style: input.style, distance: input.distance, heading: input.heading, radius: r)
        b.sideSpin = clamp(input.sideSpin, -1, 1) * 0.55
        b.backSpin = clamp(input.style.naturalBackspin + input.backSpin, 0, 1)
        b.rollHeading = input.heading
        bodies.removeAll { $0.id == b.id }
        bodies.append(b)
        trace = ThrowTrace(id: b.id)
        return b.id
    }

    // MARK: Step

    mutating func step(_ events: inout [PhysicsEvent]) {
        let dt = World.dt
        let g = World.gravity
        let spec = field.kind.spec
        time += dt

        for i in bodies.indices where bodies[i].alive && !bodies[i].resting {
            var b = bodies[i]
            if !b.grounded {
                b.v.z -= g * dt
                b.p += b.v * dt
                if b.p.z <= b.radius && b.v.z < 0 {
                    b.p.z = b.radius
                    let impact = -b.v.z
                    let first = !b.landed
                    if first {
                        b.firstLanding = b.ground
                        b.firstLandingTime = time
                    }
                    b.landed = true
                    var h = b.v.ground
                    let loss = clamp(spec.landingDrag * impact / 4.5, 0, 0.92)
                    h = h * (1 - loss)
                    if b.backSpin > 0 {
                        h = h * (1 - 0.6 * b.backSpin * min(1, impact / 3))
                        b.backSpin *= 0.35
                    }
                    if spec.scatter > 0 && h.length > 0.05 {
                        let a = rng.gaussian() * spec.scatter * min(1, impact / 3)
                        h = Vec2(h.x * cos(a) - h.y * sin(a), h.x * sin(a) + h.y * cos(a))
                    }
                    if impact * spec.restitution > 0.35 {
                        b.v = Vec3(h, z: impact * spec.restitution)
                    } else {
                        b.v = Vec3(h, z: 0)
                        b.grounded = true
                    }
                    events.append(.landed(id: b.id, at: b.ground, impact: impact, first: first))
                }
            } else {
                let slopeAccel = field.slope(at: b.ground) * (-g)
                let v = b.v.ground
                let s = v.length
                var nv: Vec2
                if s > 1e-6 {
                    let dir = v / s
                    var a = slopeAccel
                    a += dir.perpendicular * b.sideSpin
                    b.sideSpin *= exp(-dt / 0.9)
                    nv = v + a * dt
                    let ns = nv.length
                    let friction = spec.rollDecel * dt
                    nv = ns <= friction ? .zero : nv * ((ns - friction) / ns)
                } else {
                    nv = slopeAccel.length > spec.rollDecel ? slopeAccel * dt : .zero
                }
                b.v = Vec3(nv, z: 0)
                b.p += Vec3(nv * dt, z: 0)
                b.p.z = b.radius
                let ns = nv.length
                if ns > 1e-6 {
                    b.roll += ns * dt / b.radius
                    b.rollHeading = nv.heading
                }
                if ns < 0.004 && slopeAccel.length <= spec.rollDecel {
                    b.v = .zero
                    b.resting = true
                }
            }
            if b.p.z < b.radius + 0.08 && !Piste.isInside(b.ground) {
                b.alive = false
                b.resting = true
                b.v = .zero
                events.append(.dead(id: b.id, at: b.ground))
            }
            bodies[i] = b
        }

        collide(&events)
    }

    private mutating func collide(_ events: inout [PhysicsEvent]) {
        let n = bodies.count
        guard n > 1 else { return }
        for i in 0..<(n - 1) {
            guard bodies[i].alive else { continue }
            for j in (i + 1)..<n {
                guard bodies[j].alive else { continue }
                if bodies[i].resting && bodies[j].resting { continue }
                var a = bodies[i]
                var b = bodies[j]
                let beforeA = a.ground
                let beforeB = b.ground
                let d = b.p - a.p
                let minD = a.radius + b.radius
                let dist = d.length
                guard dist < minD, dist > 1e-9 else { continue }
                let normal = d * (1 / dist)
                let inverseA = 1 / a.mass
                let inverseB = 1 / b.mass
                // Separate them, by mass.
                let overlap = minD - dist
                var pushA = normal * (-overlap * inverseA / (inverseA + inverseB))
                var pushB = normal * (overlap * inverseB / (inverseA + inverseB))
                if a.grounded { pushA.z = 0 }
                if b.grounded { pushB.z = 0 }
                a.p += pushA
                b.p += pushB
                let closing = (b.v - a.v).dot(normal)
                if closing < 0 {
                    let wood = a.kind.isJack || b.kind.isJack
                    let e = wood ? Material.steelOnWood : Material.steelOnSteel
                    let impulse = -(1 + e) * closing / (inverseA + inverseB)
                    a.v -= normal * (impulse * inverseA)
                    b.v += normal * (impulse * inverseB)
                    for k in 0..<2 {
                        var body = k == 0 ? a : b
                        if body.grounded {
                            if body.v.z > 0.6 {
                                body.grounded = false
                            } else {
                                body.v.z = 0
                            }
                        }
                        body.resting = false
                        if k == 0 { a = body } else { b = body }
                    }
                    if var t = trace, t.firstHitID == nil, t.id == a.id || t.id == b.id {
                        let other = t.id == a.id ? b : a
                        let thrown = t.id == a.id ? a : b
                        t.firstHitID = other.id
                        // Striking as it comes down (in the same instant it touches) still counts as in flight.
                        t.hitInFlight = !thrown.landed || (time - (thrown.firstLandingTime ?? time)) < 0.03
                        t.targetBefore = t.id == a.id ? beforeB : beforeA
                        trace = t
                    }
                    let point = a.p + normal * a.radius
                    events.append(.hit(a: a.id, b: b.id, at: point, impulse: impulse, wood: wood))
                }
                bodies[i] = a
                bodies[j] = b
            }
        }
    }

    /// Runs until everything stops (or a time limit), and returns what happened.
    @discardableResult
    mutating func runToRest(maxTime: Double = 30) -> [PhysicsEvent] {
        var events: [PhysicsEvent] = []
        let limit = time + maxTime
        while !isSettled && time < limit {
            step(&events)
        }
        if !isSettled {
            for i in bodies.indices where bodies[i].alive {
                bodies[i].v = .zero
                bodies[i].resting = true
                bodies[i].grounded = true
                bodies[i].p.z = bodies[i].radius
            }
        }
        return events
    }

    /// True when the last throw was a carreau: struck an opposing boule in flight,
    /// knocked it well away and stayed close to where it was.
    var lastThrowWasCarreau: Bool {
        guard let t = trace, t.hitInFlight, let targetID = t.firstHitID, let before = t.targetBefore,
              let thrown = body(t.id), thrown.alive, let target = body(targetID),
              let thrownTeam = thrown.kind.team, let targetTeam = target.kind.team, thrownTeam != targetTeam
        else { return false }
        let stayed = thrown.ground.distance(to: before) <= 0.3
        let knocked = !target.alive || target.ground.distance(to: before) >= 0.6
        return stayed && knocked
    }
}
