import SpriteKit
import UIKit
import simd

/// The terrain in perspective, the boules and every effect. All drawn from a `SceneSource`.
@MainActor
final class GameScene: SKScene {
    weak var source: SceneSource?
    let terrain: TerrainKind
    let look: TerrainLook
    var reduceMotion = false

    // Camera, in metres.
    private var camPos = Vec3(0, -2, 2.4)
    private var camTarget = Vec3(0, 6, 0)
    private var right = Vec3(1, 0, 0)
    private var up = Vec3(0, 0, 1)
    private var forward = Vec3(0, 1, 0)
    private var focal: Double = 800
    private var shake = 0.0
    private var shakeOffset = Vec3.zero
    private var lastTime: TimeInterval = 0
    private var clock = 0.0
    private var showcaseTime = 0.0

    // Nodes.
    private let groundNode = SKSpriteNode(color: .black, size: CGSize(width: 10, height: 10))
    private var uCam: SKUniform!
    private var uRight: SKUniform!
    private var uUp: SKUniform!
    private var uFwd: SKUniform!
    private var uSize: SKUniform!
    private var uFocal: SKUniform!
    private var uCircle: SKUniform!
    private let backdrop: SKSpriteNode
    private let shadowLayer = SKNode()
    private let markLayer = SKNode()
    private let bodyLayer = SKNode()
    private let overlayLayer = SKNode()
    private let effectLayer = SKNode()
    private let skyLayer = SKNode()
    private var bodyNodes: [Int: BodyNode] = [:]
    private var markNodes: [SKSpriteNode] = []
    private let aimMark = SKShapeNode()
    private let aimLine = SKShapeNode()
    private let aimArc = SKShapeNode()
    private let holderRing = SKShapeNode()
    private var scoringRings: [Int: SKShapeNode] = [:]
    private let targetRing = SKShapeNode()
    private let trailNode = SKShapeNode()
    /// The flight of the last boule thrown, in world space, so it stays in place as the camera moves.
    private var trailPoints: [Vec3] = []
    private var trailID: Int?
    private var ringNodes: [SKShapeNode] = []
    private var tapeNodes: [Int: (SKShapeNode, SKLabelNode)] = [:]
    private let flashNode = SKSpriteNode(color: .white, size: CGSize(width: 10, height: 10))
    private var ambient: SKEmitterNode?
    private var nextFlyer = 6.0

    /// For the distances on the tape.
    var locale = Locale.current

    init(terrain: TerrainKind, field: TerrainField, size: CGSize) {
        self.terrain = terrain
        look = TerrainLook.of(terrain)
        backdrop = SKSpriteNode(texture: SKTexture(image: TerrainArt.backdrop(terrain)))
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = .zero
        backgroundColor = UIColor(hex: look.skyHorizon)
        buildGround(field: field)
        backdrop.anchorPoint = CGPoint(x: 0.5, y: 0)
        backdrop.zPosition = 1
        backdrop.color = UIColor(hex: look.fog)
        backdrop.colorBlendFactor = 0.18
        addChild(backdrop)
        skyLayer.zPosition = 0.5
        addChild(skyLayer)
        markLayer.zPosition = 2
        shadowLayer.zPosition = 3
        overlayLayer.zPosition = 4
        bodyLayer.zPosition = 10
        effectLayer.zPosition = 500
        for n in [markLayer, shadowLayer, overlayLayer, bodyLayer, effectLayer] { addChild(n) }
        trailNode.lineCap = .round
        trailNode.lineJoin = .round
        trailNode.strokeColor = UIColor(white: 1, alpha: 0.38)
        trailNode.glowWidth = 1.5
        trailNode.zPosition = 5
        overlayLayer.addChild(trailNode)
        for shape in [aimLine, aimArc, aimMark, holderRing, targetRing] {
            shape.isAntialiased = true
            overlayLayer.addChild(shape)
        }
        aimArc.zPosition = 200
        aimArc.removeFromParent()
        bodyLayer.addChild(aimArc)
        flashNode.anchorPoint = .zero
        flashNode.alpha = 0
        flashNode.zPosition = 900
        addChild(flashNode)
        buildAmbient()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func buildGround(field: TerrainField) {
        let tex = SKTexture(image: TerrainArt.ground(field))
        tex.usesMipmaps = true
        tex.filteringMode = .linear
        let shader = SKShader(source: GroundShader.source)
        uCam = SKUniform(name: "u_cam", vectorFloat3: .zero)
        uRight = SKUniform(name: "u_right", vectorFloat3: .zero)
        uUp = SKUniform(name: "u_up", vectorFloat3: .zero)
        uFwd = SKUniform(name: "u_fwd", vectorFloat3: .zero)
        uSize = SKUniform(name: "u_size", vectorFloat2: .zero)
        uFocal = SKUniform(name: "u_focal", float: 800)
        uCircle = SKUniform(name: "u_circle", vectorFloat3: SIMD3(0, Float(Piste.circleY), 1))
        let sun = look.sunDirection
        shader.uniforms = [
            uCam, uRight, uUp, uFwd, uSize, uFocal, uCircle,
            SKUniform(name: "u_ground", texture: tex),
            SKUniform(name: "u_skyTop", vectorFloat3: GroundShader.rgb(look.skyTop)),
            SKUniform(name: "u_skyHorizon", vectorFloat3: GroundShader.rgb(look.skyHorizon)),
            SKUniform(name: "u_sunColor", vectorFloat3: GroundShader.rgb(look.sunColor)),
            SKUniform(name: "u_sun", vectorFloat3: SIMD3(Float(sun.x), Float(sun.y), Float(sun.z))),
            SKUniform(name: "u_tint", vectorFloat3: SIMD3(Float(look.tint.0), Float(look.tint.1), Float(look.tint.2))),
            SKUniform(name: "u_fog", vectorFloat3: GroundShader.rgb(look.fog)),
            SKUniform(name: "u_dapple", float: Float(look.dapple)),
            SKUniform(name: "u_area", vectorFloat4: SIMD4(Float(TerrainArt.groundMinX), Float(TerrainArt.groundMinY),
                                                          Float(TerrainArt.groundWidth), Float(TerrainArt.groundLength))),
        ]
        groundNode.shader = shader
        groundNode.anchorPoint = .zero
        groundNode.zPosition = 0
        addChild(groundNode)
    }

    private func buildAmbient() {
        let e = SKEmitterNode()
        e.particleTexture = SKTexture(image: ParticleArt.image(for: look.particles))
        e.particleBirthRate = look.particles == .dust ? 6 : 2.2
        e.particleLifetime = 9
        e.particleLifetimeRange = 3
        e.particleAlpha = look.particles == .dust ? 0.4 : 0.85
        e.particleAlphaRange = 0.2
        e.particleAlphaSpeed = -0.06
        e.particleScale = look.particles == .dust ? 0.25 : 0.5
        e.particleScaleRange = 0.25
        e.particleSpeed = look.particles == .dust ? 12 : 40
        e.particleSpeedRange = 18
        e.emissionAngle = -.pi / 2 - 0.5
        e.emissionAngleRange = 0.8
        e.particleRotationRange = .pi * 2
        e.particleRotationSpeed = look.particles == .dust ? 0 : 1.2
        e.yAcceleration = look.particles == .dust ? 2 : -8
        e.xAcceleration = 6
        e.particleColorBlendFactor = 0
        e.zPosition = 450
        e.advanceSimulationTime(10)
        ambient = e
        addChild(e)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        groundNode.size = size
        flashNode.size = size
        uSize?.vectorFloat2Value = SIMD2(Float(size.width), Float(size.height))
        focal = Double(min(size.height * 1.3, size.width * 1.9))
        ambient?.position = CGPoint(x: size.width * 0.6, y: size.height + 20)
        ambient?.particlePositionRange = CGVector(dx: size.width * 1.4, dy: 40)
    }

    // MARK: Frame

    override func update(_ currentTime: TimeInterval) {
        let dt = lastTime == 0 ? 1.0 / 60 : min(currentTime - lastTime, 1.0 / 20)
        lastTime = currentTime
        clock += dt
        guard let source else { return }
        source.tick(dt)
        for effect in source.drainEffects() { apply(effect) }
        moveCamera(dt: dt, source: source)
        updateUniforms(source: source)
        placeBackdrop()
        drawBodies(source: source, dt: dt)
        drawTrail(source: source, dt: dt)
        drawMarks(source: source)
        drawOverlays(source: source)
        updateFlyers(dt: dt)
    }

    // MARK: Camera

    private func moveCamera(dt: Double, source: SceneSource) {
        let world = source.world
        var goalPos = camPos
        var goalTarget = camTarget
        var rate = 2.4
        let jack = world.liveJack?.ground ?? Vec2(source.circle.x, source.circle.y + 7.5)
        switch source.cameraFocus {
        case let .aim(c, lookAt):
            goalPos = Vec3(c.x * 0.85, c.y - 2.3, 2.4)
            goalTarget = Vec3(c.x * 0.4 + lookAt.x * 0.6, c.y + 5.2, 0)
            rate = 2.0
        case let .follow(id):
            if let b = world.body(id), b.alive {
                goalPos = Vec3(b.p.x * 0.6, max(b.p.y - 3.4, -2.4), 1.7 + b.p.z * 0.45)
                goalTarget = Vec3(b.p.x, b.p.y + 1.6, b.p.z * 0.4)
                rate = 2.8
            }
        case .jack:
            goalPos = Vec3(jack.x * 0.8, jack.y - 2.7, 1.55)
            goalTarget = Vec3(jack.x, jack.y + 0.35, 0)
            rate = 2.2
        case .measure:
            goalPos = Vec3(jack.x, jack.y - 1.05, 0.95)
            goalTarget = Vec3(jack.x, jack.y + 0.15, 0)
            rate = 2.6
        case .overview:
            goalPos = Vec3(jack.x * 0.7, jack.y - 3.2, 2.3)
            goalTarget = Vec3(jack.x, jack.y + 0.25, 0)
            rate = 1.8
        case let .replay(at):
            goalPos = Vec3(at.x + 0.75, at.y - 1.5, 0.6)
            goalTarget = Vec3(at.x, at.y + 0.1, 0.08)
            rate = 6
        case .showcase:
            showcaseTime += dt
            let t = showcaseTime
            goalPos = Vec3(sin(t * 0.07) * 0.9, 4.6 + sin(t * 0.05) * 0.5, 1.25 + sin(t * 0.09) * 0.15)
            goalTarget = Vec3(sin(t * 0.06 + 1) * 0.3, 9.6, 0.1)
            rate = reduceMotion ? 0 : 0.6
            if camPos == Vec3(0, -2, 2.4) { camPos = goalPos; camTarget = goalTarget }
        }
        let k = rate == 0 ? 0 : 1 - exp(-dt * rate)
        camPos += (goalPos - camPos) * k
        camTarget += (goalTarget - camTarget) * k
        if shake > 0.001 && !reduceMotion {
            shake *= exp(-dt * 9)
            shakeOffset = Vec3(Double.random(in: -1...1), 0, Double.random(in: -1...1)) * (shake * 0.04)
        } else {
            shakeOffset = .zero
        }
        let eye = camPos + shakeOffset
        forward = (camTarget - eye).normalized
        right = forward.cross(Vec3(0, 0, 1)).normalized
        up = right.cross(forward)
    }

    /// Screen point for a world point, and its depth; nil behind the camera.
    func project(_ p: Vec3) -> (CGPoint, Double)? {
        let d = p - (camPos + shakeOffset)
        let zc = d.dot(forward)
        guard zc > 0.05 else { return nil }
        let x = d.dot(right) * focal / zc
        let y = d.dot(up) * focal / zc
        return (CGPoint(x: Double(size.width) / 2 + x, y: Double(size.height) / 2 + y), zc)
    }

    private func updateUniforms(source: SceneSource) {
        let eye = camPos + shakeOffset
        uCam.vectorFloat3Value = SIMD3(Float(eye.x), Float(eye.y), Float(eye.z))
        uRight.vectorFloat3Value = SIMD3(Float(right.x), Float(right.y), Float(right.z))
        uUp.vectorFloat3Value = SIMD3(Float(up.x), Float(up.y), Float(up.z))
        uFwd.vectorFloat3Value = SIMD3(Float(forward.x), Float(forward.y), Float(forward.z))
        uFocal.floatValue = Float(focal)
        uCircle.vectorFloat3Value = SIMD3(Float(source.circle.x), Float(source.circle.y), source.showCircle ? 1 : 0)
    }

    private func placeBackdrop() {
        let y = TerrainArt.backdropY
        let cx = camPos.x * 0.6
        guard let (bottom, zc) = project(Vec3(cx, y, 0)), let (top, _) = project(Vec3(cx, y, TerrainArt.backdropHeight)) else {
            backdrop.isHidden = true
            return
        }
        backdrop.isHidden = false
        backdrop.position = bottom
        backdrop.size = CGSize(width: TerrainArt.backdropWidth * focal / zc, height: max(1, top.y - bottom.y))
    }

    // MARK: Bodies

    private func drawBodies(source: SceneSource, dt: Double) {
        let world = source.world
        var seen = Set<Int>()
        let sunScreen = atan2(look.sunDirection.dot(up) + 0.6, look.sunDirection.dot(right))
        let offset = look.shadowOffset
        var fastest = 0.0
        for b in world.bodies {
            seen.insert(b.id)
            let node: BodyNode
            if let n = bodyNodes[b.id] {
                node = n
            } else {
                let set: BouleSet? = b.kind.isJack ? nil : (b.kind.team == .a ? source.playerSet : source.rivalSet)
                node = BodyNode(set: set)
                bodyNodes[b.id] = node
                bodyLayer.addChild(node)
                shadowLayer.addChild(node.shadow)
            }
            if !b.alive {
                if !node.dying {
                    node.dying = true
                    node.run(.sequence([.fadeOut(withDuration: 0.6), .hide()]))
                    node.shadow.run(.sequence([.fadeOut(withDuration: 0.4), .hide()]))
                }
            } else if node.dying {
                node.dying = false
                node.removeAllActions()
                node.alpha = 1
                node.isHidden = false
                node.shadow.removeAllActions()
                node.shadow.alpha = 1
                node.shadow.isHidden = false
            }
            fastest = max(fastest, b.grounded && b.alive ? b.v.ground.length : 0)
            guard let (pt, zc) = project(b.p) else {
                node.isHidden = true
                node.shadow.isHidden = true
                continue
            }
            if !node.dying { node.isHidden = false; node.shadow.isHidden = false }
            let minR: Double = b.kind.isJack ? 3.2 : 5.5
            let r = max(minR, b.radius * focal / zc)
            node.position = pt
            node.zPosition = CGFloat(200 - zc)
            node.setRadius(CGFloat(r))
            // Grooves turn with the roll; in flight the boule spins on its own.
            if !b.grounded && !b.resting { node.flightSpin += dt * 9 } else if b.grounded { node.flightSpin *= 0.9 }
            var screenAngle = 0.0
            if let (ahead, _) = project(b.p + Vec3(Vec2.heading(b.rollHeading) * 0.2, z: 0)) {
                screenAngle = atan2(Double(ahead.y - pt.y), Double(ahead.x - pt.x))
            }
            node.setRoll(b.roll + node.flightSpin, screenAngle: screenAngle - .pi / 2, sunAngle: sunScreen)
            // Shadow on the ground, further and softer as it rises.
            let h = max(0, b.p.z - b.radius)
            let g = b.ground + offset * (h + b.radius * 0.7)
            if let (sp, szc) = project(Vec3(g, z: 0)) {
                let dir = (Vec3(g, z: 0) - camPos).normalized
                let squash = clamp(abs(dir.z) * 1.6, 0.22, 1)
                let w = max(minR * 2, b.radius * focal / szc * 2) * (1.15 + h * 0.6)
                node.shadow.position = sp
                node.shadow.size = CGSize(width: w * 1.25, height: w * squash)
                node.shadow.alpha = node.dying ? node.shadow.alpha : CGFloat(0.75 / (1 + h * 2.5))
                node.shadow.zRotation = CGFloat(atan2(offset.y, offset.x) * 0.15)
            }
        }
        for (id, node) in bodyNodes where !seen.contains(id) {
            node.removeFromParent()
            node.shadow.removeFromParent()
            bodyNodes[id] = nil
        }
        if source.cameraFocus != .showcase {
            SoundEngine.shared.setRoll(speed: fastest, terrain: terrain)
        }
    }

    /// A faint line behind a boule in the air, fading once it has landed.
    private func drawTrail(source: SceneSource, dt: Double) {
        let flying = source.world.bodies.first { $0.alive && !$0.grounded && !$0.resting && $0.p.z > $0.radius + 0.02 && $0.speed > 1 }
        if let b = flying {
            if b.id != trailID {
                trailID = b.id
                trailPoints = []
            }
            if trailPoints.last.map({ ($0 - b.p).length > 0.07 }) ?? true { trailPoints.append(b.p) }
            trailNode.alpha = reduceMotion ? 0 : 1
        } else {
            trailNode.alpha = max(0, trailNode.alpha - CGFloat(dt * 1.4))
            if trailNode.alpha == 0 { trailPoints = [] }
        }
        guard trailPoints.count > 1 else {
            trailNode.path = nil
            return
        }
        let path = CGMutablePath()
        var started = false
        for p in trailPoints {
            guard let (pt, _) = project(p) else { continue }
            if started { path.addLine(to: pt) } else { path.move(to: pt); started = true }
        }
        trailNode.path = path
        trailNode.lineWidth = 2
    }

    private func drawMarks(source: SceneSource) {
        let marks = source.marks
        while markNodes.count < marks.count {
            let n = SKSpriteNode(texture: SKTexture(image: BouleArt.shadow))
            n.alpha = 0.32
            markLayer.addChild(n)
            markNodes.append(n)
        }
        for (i, n) in markNodes.enumerated() {
            guard i < marks.count, let (p, zc) = project(Vec3(marks[i], z: 0)) else {
                n.isHidden = true
                continue
            }
            n.isHidden = false
            n.position = p
            let dir = (Vec3(marks[i], z: 0) - camPos).normalized
            let w = max(5, 0.09 * focal / zc)
            n.size = CGSize(width: w, height: w * clamp(abs(dir.z) * 1.6, 0.2, 1))
        }
    }

    // MARK: Overlays

    private func groundPath(center: Vec2, radius: Double, segments: Int = 40) -> CGPath? {
        let path = CGMutablePath()
        var started = false
        for i in 0...segments {
            let a = Double(i) / Double(segments) * 2 * .pi
            guard let (p, _) = project(Vec3(center + Vec2(cos(a), sin(a)) * radius, z: 0)) else { continue }
            if started { path.addLine(to: p) } else { path.move(to: p); started = true }
        }
        return started ? path : nil
    }

    private func drawOverlays(source: SceneSource) {
        let world = source.world
        let pulse = 0.55 + 0.45 * sin(clock * 5)

        // Aim: landing mark, a short line and the height arc.
        if let aim = source.aimPreview {
            let radius = aim.isJack ? Material.jackRadius : Material.bouleRadius
            let landing = Launch.landingPoint(circle: aim.circle, input: aim.input)
            let color = aim.ghost ? UIColor(white: 1, alpha: 0.5) : UIColor(hex: 0xF99C00)
            let markPath = CGMutablePath()
            if let outer = groundPath(center: landing, radius: 0.16) { markPath.addPath(outer) }
            if let inner = groundPath(center: landing, radius: 0.05, segments: 20) { markPath.addPath(inner) }
            aimMark.path = markPath
            aimMark.strokeColor = color
            aimMark.lineWidth = 2.5
            aimMark.glowWidth = aim.ghost ? 0 : 2
            aimMark.alpha = aim.ghost ? 0.7 : CGFloat(0.7 + 0.3 * pulse)
            aimMark.isHidden = false

            let release = Launch.releasePoint(circle: aim.circle, style: aim.input.style, heading: aim.input.heading).ground
            let share: Double = aim.line == .on ? 0.42 : aim.line == .short ? 0.18 : 0
            if share > 0 && !aim.ghost {
                let line = CGMutablePath()
                let steps = 14
                for i in 0..<steps where i % 2 == 0 {
                    let a = release + (landing - release) * (share * Double(i) / Double(steps))
                    let b = release + (landing - release) * (share * Double(i + 1) / Double(steps))
                    if let (pa, _) = project(Vec3(a, z: 0)), let (pb, _) = project(Vec3(b, z: 0)) {
                        line.move(to: pa)
                        line.addLine(to: pb)
                    }
                }
                aimLine.path = line
                aimLine.strokeColor = UIColor(white: 1, alpha: 0.85)
                aimLine.lineWidth = 3
                aimLine.lineCap = .round
                aimLine.isHidden = false
            } else {
                aimLine.isHidden = true
            }
            if aim.line != .off && !aim.ghost {
                let points = Launch.arc(circle: aim.circle, input: aim.input, radius: radius, samples: 30)
                let shown = aim.line == .on ? points : Array(points.prefix(points.count / 2))
                let arc = CGMutablePath()
                var started = false
                for p in shown {
                    guard let (sp, _) = project(p) else { continue }
                    if started { arc.addLine(to: sp) } else { arc.move(to: sp); started = true }
                }
                aimArc.path = arc
                aimArc.strokeColor = UIColor(white: 1, alpha: 0.4)
                aimArc.lineWidth = 1.5
                aimArc.zPosition = 300
                aimArc.isHidden = false
            } else {
                aimArc.isHidden = true
            }
        } else {
            aimMark.isHidden = true
            aimLine.isHidden = true
            aimArc.isHidden = true
        }

        // The boule holding the point.
        if let id = source.holderID, let b = world.body(id), b.alive, let path = groundPath(center: b.ground, radius: 0.075) {
            holderRing.path = path
            holderRing.strokeColor = UIColor(hex: 0xFCBB00)
            holderRing.lineWidth = 2.5
            holderRing.glowWidth = 3
            holderRing.alpha = CGFloat(0.35 + 0.65 * pulse)
            holderRing.isHidden = false
        } else {
            holderRing.isHidden = true
        }

        // Scoring boules light up one by one.
        let scoring = Set(source.scoringIDs)
        for (id, ring) in scoringRings where !scoring.contains(id) {
            ring.removeFromParent()
            scoringRings[id] = nil
        }
        for id in scoring {
            guard let b = world.body(id), let path = groundPath(center: b.ground, radius: 0.085) else { continue }
            let ring = scoringRings[id] ?? {
                let r = SKShapeNode()
                r.strokeColor = UIColor(hex: 0xF99C00)
                r.fillColor = UIColor(hex: 0xF99C00, alpha: 0.25)
                r.lineWidth = 3
                r.glowWidth = 5
                overlayLayer.addChild(r)
                scoringRings[id] = r
                if !reduceMotion {
                    r.setScale(1)
                    r.alpha = 0
                    r.run(.fadeIn(withDuration: 0.2))
                }
                return r
            }()
            ring.path = path
        }

        // Training rings and the marked boule.
        if let rings = source.rings {
            while ringNodes.count < rings.radii.count {
                let n = SKShapeNode()
                n.lineWidth = 2
                overlayLayer.addChild(n)
                ringNodes.append(n)
            }
            for (i, n) in ringNodes.enumerated() {
                guard i < rings.radii.count, let p = groundPath(center: rings.center, radius: rings.radii[i], segments: 56) else {
                    n.isHidden = true
                    continue
                }
                n.path = p
                n.isHidden = false
                let colors: [UIColor] = [UIColor(hex: 0xFCBB00), UIColor(hex: 0xF99C00), UIColor(white: 1, alpha: 0.8)]
                n.strokeColor = colors[min(i, colors.count - 1)].withAlphaComponent(0.85)
                n.fillColor = UIColor(hex: 0xF99C00, alpha: i == 0 ? 0.14 : 0.04)
            }
        } else {
            ringNodes.forEach { $0.isHidden = true }
        }
        if let id = source.targetID, let b = world.body(id), b.alive, let path = groundPath(center: b.ground, radius: 0.1) {
            targetRing.path = path
            targetRing.strokeColor = UIColor(hex: 0xEF4444)
            targetRing.lineWidth = 2.5
            targetRing.alpha = CGFloat(0.5 + 0.5 * pulse)
            targetRing.isHidden = false
        } else {
            targetRing.isHidden = true
        }

        drawTape(source: source)
    }

    private func drawTape(source: SceneSource) {
        let ids = Set(source.measureIDs)
        for (id, nodes) in tapeNodes where !ids.contains(id) {
            nodes.0.removeFromParent()
            nodes.1.removeFromParent()
            tapeNodes[id] = nil
        }
        guard let jack = source.world.liveJack, !ids.isEmpty else { return }
        let progress = smoothstep(source.measureProgress)
        var best: (Int, Double)?
        for id in ids {
            guard let b = source.world.body(id), b.alive else { continue }
            let d = b.ground.distance(to: jack.ground)
            if best == nil || d < best!.1 { best = (id, d) }
        }
        for id in ids {
            guard let b = source.world.body(id), b.alive else { continue }
            let nodes = tapeNodes[id] ?? {
                let line = SKShapeNode()
                line.lineCap = .round
                let label = SKLabelNode(fontNamed: "SFProRounded-Bold")
                label.fontSize = 17
                label.fontColor = .white
                label.verticalAlignmentMode = .bottom
                label.zPosition = 2
                overlayLayer.addChild(line)
                effectLayer.addChild(label)
                tapeNodes[id] = (line, label)
                SoundEngine.shared.play(.tape)
                return (line, label)
            }()
            let gap = max(0, b.ground.distance(to: jack.ground) - b.radius - jack.radius)
            let start = jack.ground
            let end = jack.ground + (b.ground - jack.ground) * progress
            let path = CGMutablePath()
            if let (pa, _) = project(Vec3(start, z: 0.004)), let (pb, _) = project(Vec3(end, z: 0.004)) {
                path.move(to: pa)
                path.addLine(to: pb)
                nodes.1.position = CGPoint(x: pb.x, y: pb.y + 16)
            }
            let winner = progress >= 0.999 && best?.0 == id
            nodes.0.path = path
            nodes.0.strokeColor = winner ? UIColor(hex: 0xFCBB00) : UIColor(hex: 0xF4E3A0)
            nodes.0.lineWidth = winner ? 4 : 3
            nodes.0.glowWidth = winner ? 3 : 0
            let cm = gap * 100 * progress
            nodes.1.text = cm < 10 ? String(format: "%.1f cm", locale: locale, cm) : String(format: "%.0f cm", cm)
            nodes.1.fontColor = winner ? UIColor(hex: 0xFCBB00) : .white
            nodes.1.setScale(winner ? 1.2 : 1)
        }
    }

    // MARK: Effects

    private func apply(_ effect: SceneEffect) {
        switch effect {
        case let .dust(at, strength):
            guard let (p, zc) = project(Vec3(at, z: 0)) else { return }
            let e = ParticleArt.dust(look: look, terrain: terrain, strength: strength, scale: CGFloat(focal / zc / 60))
            e.position = p
            e.zPosition = CGFloat(200 - zc) + 0.5
            bodyLayer.addChild(e)
            e.run(.sequence([.wait(forDuration: 1.6), .removeFromParent()]))
        case let .sparks(at, strength, wood):
            guard !wood, let (p, zc) = project(at) else { return }
            let e = ParticleArt.sparks(strength: strength, scale: CGFloat(focal / zc / 60))
            e.position = p
            e.zPosition = CGFloat(200 - zc) + 1
            bodyLayer.addChild(e)
            e.run(.sequence([.wait(forDuration: 0.6), .removeFromParent()]))
        case let .shake(s):
            shake = max(shake, s)
        case .flash:
            guard !reduceMotion else { return }
            flashNode.removeAllActions()
            flashNode.alpha = 0.45
            flashNode.run(.fadeOut(withDuration: 0.35))
        case let .carreau(at):
            guard let (p, zc) = project(Vec3(at, z: Material.bouleRadius)) else { return }
            let e = ParticleArt.sparks(strength: 1, scale: CGFloat(focal / zc / 40))
            e.numParticlesToEmit = 90
            e.position = p
            e.zPosition = 400
            bodyLayer.addChild(e)
            e.run(.sequence([.wait(forDuration: 1.2), .removeFromParent()]))
        case let .score(id):
            guard let b = source?.world.body(id), let (p, _) = project(b.p) else { return }
            let e = ParticleArt.sparks(strength: 0.4, scale: 0.8)
            e.particleColor = UIColor(hex: 0xFCBB00)
            e.position = p
            e.zPosition = 400
            bodyLayer.addChild(e)
            e.run(.sequence([.wait(forDuration: 0.8), .removeFromParent()]))
        }
    }

    /// Now and then a bird or a gull crosses the sky.
    private func updateFlyers(dt: Double) {
        guard !reduceMotion else { return }
        nextFlyer -= dt
        guard nextFlyer <= 0 else { return }
        nextFlyer = Double.random(in: 9...20)
        let horizonY: CGFloat = {
            guard let (p, _) = project(Vec3(camPos.x, 60, 0)) else { return size.height * 0.75 }
            return p.y
        }()
        guard horizonY < size.height - 40 else { return }
        let bird = SKSpriteNode(texture: SKTexture(image: ParticleArt.bird(gull: terrain == .beach)))
        let s = CGFloat.random(in: 0.5...0.9)
        bird.setScale(s)
        bird.alpha = 0.8
        let leftToRight = Bool.random()
        let y = CGFloat.random(in: (horizonY + 30)...max(horizonY + 31, size.height - 30))
        bird.position = CGPoint(x: leftToRight ? -40 : size.width + 40, y: y)
        bird.xScale = leftToRight ? s : -s
        bird.zPosition = 0.6
        skyLayer.addChild(bird)
        let flap = SKAction.repeatForever(.sequence([.scaleY(to: s * 0.4, duration: 0.18), .scaleY(to: s, duration: 0.18)]))
        bird.run(flap)
        let travel = SKAction.moveBy(x: (leftToRight ? 1 : -1) * (size.width + 80), y: CGFloat.random(in: -30...40), duration: Double.random(in: 7...11))
        bird.run(.sequence([travel, .removeFromParent()]))
    }
}

/// A boule or the jack on screen: base, turning grooves, a highlight and its own shadow.
@MainActor
final class BodyNode: SKNode {
    let set: BouleSet?
    let base: SKSpriteNode
    let grooves = SKSpriteNode()
    let highlight: SKSpriteNode
    let shadow: SKSpriteNode
    var dying = false
    var flightSpin = 0.0
    private var frameIndex = -1
    private var radius: CGFloat = 0

    init(set: BouleSet?) {
        self.set = set
        base = SKSpriteNode(texture: SKTexture(image: set.map { BouleArt.base($0) } ?? BouleArt.jack))
        highlight = SKSpriteNode(texture: SKTexture(image: BouleArt.highlight))
        highlight.blendMode = .screen
        shadow = SKSpriteNode(texture: SKTexture(image: BouleArt.shadow))
        super.init()
        addChild(base)
        addChild(grooves)
        addChild(highlight)
        grooves.zPosition = 0.1
        highlight.zPosition = 0.2
        highlight.alpha = set == nil ? 0.6 : 0.95
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func setRadius(_ r: CGFloat) {
        guard abs(r - radius) > 0.05 else { return }
        radius = r
        let s = CGSize(width: r * 2, height: r * 2)
        base.size = s
        grooves.size = s
        highlight.size = s
    }

    func setRoll(_ roll: Double, screenAngle: Double, sunAngle: Double) {
        highlight.zRotation = CGFloat(sunAngle - 3 * .pi / 4)
        guard let set else {
            base.zRotation = CGFloat(screenAngle - roll * 0.5)
            return
        }
        let frames = BouleArt.rollFrames
        let f = Int((roll / (2 * .pi) * Double(frames)).rounded(.down)) % frames
        if f != frameIndex {
            frameIndex = f
            if let img = BouleArt.grooves(set, frame: f) {
                grooves.texture = SKTexture(image: img)
            }
        }
        grooves.zRotation = CGFloat(screenAngle)
    }
}
