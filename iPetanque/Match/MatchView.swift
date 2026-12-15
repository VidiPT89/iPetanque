import SwiftUI
import SpriteKit
import StoreKit

struct MatchView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var controller: MatchController
    @State private var scene: GameScene?
    @State private var axPower = 0.5
    @State private var axLateral = 0.0

    init(config: MatchConfig, app: AppModel) {
        _controller = State(initialValue: MatchController(config: config, app: app, snapshot: app.resumeSnapshot))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let scene {
                    SpriteView(scene: scene, preferredFramesPerSecond: 120, options: [.ignoresSiblingOrder])
                        .accessibilityHidden(true)
                }
                throwSurface(size: geo.size)
                hud(geo: geo)
                bannerView
                overlays
            }
            .ignoresSafeArea()
            .onAppear {
                guard scene == nil else { return }
                let s = GameScene(terrain: controller.terrain, field: controller.fieldForScene, size: geo.size)
                s.reduceMotion = reduceMotion
                s.source = controller
                s.locale = app.lang.locale
                controller.reduceMotion = reduceMotion
                scene = s
                SoundEngine.shared.setAmbience(controller.terrain)
                controller.start()
                if app.demoTopView {
                    app.demoTopView = false
                    Task {
                        try? await Task.sleep(for: .seconds(2.5))
                        controller.showTopView = true
                    }
                }
                #if DEBUG
                if app.demoShot {
                    app.demoShot = false
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        controller.demoShot()
                    }
                }
                #endif
            }
        }
        .statusBarHidden()
        .onDisappear { controller.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active && controller.phase != .finished {
                controller.cancelAim()
                controller.paused = true
                controller.save()
            }
        }
        .onChange(of: controller.paused) { _, p in scene?.isPaused = p }
    }

    // MARK: Throwing

    private func throwSurface(size: CGSize) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard controller.humanAiming else { return }
                        if !controller.aiming { controller.beginAim() }
                        controller.updateAim(translation: value.translation, viewSize: size)
                    }
                    .onEnded { value in
                        controller.releaseAim(velocity: value.velocity)
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(app.t(.throwAction))
            .accessibilityValue(throwDescription)
            .accessibilityAddTraits(.isButton)
            .accessibilityAdjustableAction { dir in
                switch dir {
                case .increment: axPower = min(1, axPower + 0.05)
                case .decrement: axPower = max(0.05, axPower - 0.05)
                @unknown default: break
                }
            }
            .accessibilityAction { controller.accessibleThrow(power: axPower, lateral: axLateral) }
            // A positive heading turns towards +x, which is the right of the screen.
            .accessibilityAction(named: Text(app.t(.aimLeft))) { axLateral = max(-0.3, axLateral - 0.02) }
            .accessibilityAction(named: Text(app.t(.aimRight))) { axLateral = min(0.3, axLateral + 0.02) }
            .accessibilityHidden(!controller.humanAiming)
            .accessibilityIdentifier("throwSurface")
    }

    /// For VoiceOver: the throw being prepared, then where the jack and the closest boule are.
    private var throwDescription: String {
        var parts = [app.t(controller.style.nameKey), "\(app.t(.power))\(app.lang.colon)\(app.t(.powerValue, Int(axPower * 100)))"]
        let degrees = Int((abs(axLateral) * 180 / .pi).rounded())
        parts.append(degrees == 0 ? app.t(.aimStraight) : app.t(.aimOffset, app.t(axLateral < 0 ? .left : .right), degrees))
        if let jack = controller.world.liveJack {
            parts.append(app.t(.axJack, String(format: "%.1f", locale: app.lang.locale, jack.ground.distance(to: controller.circle))))
            if let (b, gap) = controller.distances().first, let team = b.kind.team {
                parts.append(app.t(.axBoule, controller.name(team), "\(Int((gap * 100).rounded()))"))
            }
        }
        return parts.joined(separator: ". ")
    }

    /// The lens shows once the jack is down, while the end is being played.
    private var showLens: Bool {
        guard controller.world.liveJack != nil, !controller.paused, !controller.showTopView else { return false }
        switch controller.phase {
        case .aiming(_, jack: false), .flying, .settling: return true
        default: return false
        }
    }

    // MARK: HUD

    @ViewBuilder
    private func hud(geo: GeometryProxy) -> some View {
        let top = geo.safeAreaInsets.top
        let bottom = geo.safeAreaInsets.bottom
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                if app.settings.pauseHand == .left { pauseButton }
                Scoreboard(controller: controller)
                    .frame(maxWidth: 520)
                if app.settings.pauseHand == .right { pauseButton }
            }
            .padding(.horizontal, 14)
            .padding(.top, max(top, 12) + 4)
            // The lens sits on the turn line, on the side away from the pause button.
            ZStack(alignment: app.settings.pauseHand == .right ? .topLeading : .topTrailing) {
                turnChip
                    .frame(maxWidth: .infinity)
                if showLens {
                    JackLens(controller: controller)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            // As wide as the scoreboard and pause button, so on iPad it stays under the scoreboard.
            .frame(maxWidth: 584, alignment: app.settings.pauseHand == .right ? .leading : .trailing)
            .padding(.horizontal, 14)
            .animation(Motion.surface, value: showLens)
            Spacer()
            if controller.phase == .replaying {
                Button {
                    controller.skipReplay()
                } label: {
                    HStack(spacing: 10) {
                        Label(app.t(.replay), systemImage: "slowmo")
                        Text(app.t(.skip)).foregroundStyle(Palette.amber)
                    }
                    .font(.system(.subheadline, design: .rounded).weight(.heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 46)
                    .background(Capsule().fill(.black.opacity(0.6)))
                }
                .buttonStyle(PressableStyle())
                .padding(.bottom, max(bottom, 14) + 12)
                .transition(.opacity)
                .accessibilityIdentifier("skipReplay")
            }
            if controller.humanAiming {
                VStack(spacing: 12) {
                    if controller.aiming {
                        PowerMeter(power: controller.power)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Text(app.t(.pullHint))
                            .font(Typo.label)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Capsule().fill(.black.opacity(0.35)))
                            .modifier(Breathing(active: !reduceMotion))
                            .transition(.opacity)
                    }
                    if let lesson = controller.config.mode.lesson {
                        LessonChip(lesson: lesson)
                            .frame(maxWidth: 480)
                    } else {
                        StylePicker(selection: Binding(get: { controller.style }, set: { controller.style = $0 }),
                                    jack: controller.aimingJack)
                            .frame(maxWidth: 480)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, max(bottom, 14) + 6)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.surface, value: controller.humanAiming)
        .animation(Motion.button, value: controller.aiming)
    }

    private var pauseButton: some View {
        VStack(spacing: 10) {
            Button {
                controller.paused = true
                Haptics.shared.play(.light)
            } label: {
                Image(systemName: "pause.fill")
            }
            .buttonStyle(IconButtonStyle(onImage: true))
            .accessibilityLabel(app.t(.pause))
            .accessibilityIdentifier("pause")
            if controller.world.liveJack != nil && controller.phase != .flying && controller.phase != .replaying {
                Button {
                    controller.showTopView = true
                    SoundEngine.shared.play(.tape)
                } label: {
                    Image(systemName: "ruler.fill")
                }
                .buttonStyle(IconButtonStyle(onImage: true))
                .accessibilityLabel(app.t(.measure))
                .accessibilityIdentifier("measure")
            }
        }
    }

    @ViewBuilder
    private var turnChip: some View {
        let text: String? = {
            switch controller.phase {
            case let .aiming(team, jack):
                if controller.thinking { return app.t(.thinking, controller.name(team)) }
                if jack { return controller.config.mode == .twoPlayers ? app.t(.throwJackOf, controller.name(team)) : app.t(.throwJack) }
                if controller.config.mode == .twoPlayers { return app.t(.turnOf, controller.name(team)) }
                if controller.rules.format != .singles, case .versus = controller.config.mode {
                    let idx = controller.rules.playerIndex(.a)
                    return idx == 0 ? app.t(.yourTurn) : "\(app.t(.yourTurn)) · \(app.t(.teammate, idx + 1))"
                }
                return app.t(.yourTurn)
            default:
                return nil
            }
        }()
        if let text {
            HStack(spacing: 8) {
                if controller.thinking, let persona = controller.rivalPersona {
                    PortraitView(persona: persona, size: 28, thinking: true)
                    ThinkingDots()
                }
                Text(text)
                    .font(.system(.subheadline, design: .rounded).weight(.heavy))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
            .overlay(Capsule().strokeBorder(controller.thinking ? Color.white.opacity(0.2) : Palette.orange.opacity(0.8), lineWidth: 1.5))
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .id(text)
            .accessibilityAddTraits(.updatesFrequently)
        }
    }

    @ViewBuilder
    private var bannerView: some View {
        if let b = controller.banner {
            Group {
                if b.kind == .big {
                    Text(b.text)
                        .font(Typo.title(56))
                        .foregroundStyle(LinearGradient(colors: [Palette.amber, Palette.orange], startPoint: .top, endPoint: .bottom))
                        .shadow(color: Palette.orange.opacity(0.7), radius: 20)
                        .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
                        .transition(.scale(scale: reduceMotion ? 1 : 0.3).combined(with: .opacity))
                } else {
                    Text(b.text)
                        .font(.system(.headline, design: .rounded).weight(.heavy))
                        .foregroundStyle(b.kind == .bad ? .white : Palette.ink)
                        .padding(.horizontal, 18).padding(.vertical, 11)
                        .background(Capsule().fill(b.kind == .bad ? Palette.danger.opacity(0.9) : b.kind == .good ? Palette.amber : Color.white.opacity(0.92)))
                        .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .id(b.id)
            .offset(y: b.kind == .big ? -40 : -110)
            .allowsHitTesting(false)
            .accessibilityAddTraits(.isStaticText)
        }
    }

    // MARK: Overlays

    @ViewBuilder
    private var overlays: some View {
        ZStack {
            if case let .toss(first) = controller.phase {
                CoinToss(winner: first, startText: controller.startsText(first),
                         setA: controller.playerSet, setB: controller.rivalSet)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
            if case let .passDevice(team) = controller.phase {
                PassDeviceView(name: controller.name(team), set: team == .a ? controller.playerSet : controller.rivalSet) {
                    controller.confirmPass()
                }
                .transition(.opacity)
            }
            if controller.showTopView {
                TopView(controller: controller)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if controller.paused {
                PauseView(controller: controller)
                    .transition(.opacity)
            }
            if let result = controller.result {
                ResultView(result: result, controller: controller)
                    .transition(.opacity)
            }
        }
        .animation(Motion.surface, value: controller.paused)
        .animation(Motion.surface, value: controller.showTopView)
        .animation(Motion.surface, value: controller.result)
        .animation(Motion.pop, value: controller.banner)
    }
}

// MARK: - Pieces

/// The score at the top: both sides, boules left, the end number.
struct Scoreboard: View {
    let controller: MatchController
    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: 0) {
            side(.a)
            centre
            side(.b)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.3), radius: 12, y: 5)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("scoreboard")
    }

    private var isSolo: Bool { !controller.config.mode.isMatch }

    @ViewBuilder
    private var centre: some View {
        VStack(spacing: 3) {
            if let t = controller.training, case let .training(w) = controller.config.mode {
                Text(app.t(w.nameKey)).font(Typo.caption).foregroundStyle(Palette.amber)
                Text(app.t(.throwOf, min(t.throwIndex + 1, w.throwsPerRound), w.throwsPerRound))
                    .font(.system(.caption2, design: .rounded).weight(.bold)).foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1).fixedSize()
            } else if let t = controller.training, let lesson = controller.config.mode.lesson {
                Text(app.t(lesson.style.nameKey)).font(Typo.caption).foregroundStyle(Palette.amber)
                Text(app.t(.throwOf, min(t.throwIndex + 1, Lesson.attempts), Lesson.attempts))
                    .font(.system(.caption2, design: .rounded).weight(.bold)).foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1).fixedSize()
            } else if case .daily = controller.config.mode {
                Text(app.t(.daily)).font(Typo.caption).foregroundStyle(Palette.amber)
            } else {
                Text(app.t(.endNumber, controller.rules.endNumber))
                    .font(Typo.caption)
                    .foregroundStyle(Palette.amber)
                Text(controller.rules.target == 1 ? app.t(.oneEnd) : "\(app.t(.matchTo)) \(controller.rules.target)")
                    .font(.system(.caption2, design: .rounded).weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(minWidth: 70)
    }

    @ViewBuilder
    private func side(_ team: Team) -> some View {
        if team == .b, isSolo, controller.daily == nil {
            // Training and lessons: nobody on the other side.
            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
        } else {
            sideContent(team)
        }
    }

    private func sideContent(_ team: Team) -> some View {
        let set = team == .a ? controller.playerSet : controller.rivalSet
        let active = controller.turnTeam == team
        let holds = controller.holder == team
        let left = controller.remaining(team)
        return VStack(alignment: team == .a ? .leading : .trailing, spacing: 4) {
            HStack(spacing: 6) {
                if team == .b && !isSolo { score(team) }
                VStack(alignment: team == .a ? .leading : .trailing, spacing: 1) {
                    Text(controller.name(team))
                        .font(.system(.caption, design: .rounded).weight(.heavy))
                        .foregroundStyle(active ? Palette.amber : .white.opacity(0.85))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if holds {
                        Text("●")
                            .font(.system(size: 8))
                            .foregroundStyle(Palette.amber)
                            .accessibilityLabel(controller.holdsText(team))
                    }
                }
                if team == .a {
                    if isSolo, let t = controller.training {
                        Text("\(t.points)").font(Typo.number(30)).foregroundStyle(.white).contentTransition(.numericText())
                    } else if !isSolo {
                        score(team)
                    }
                }
            }
            if !(isSolo && team == .b) {
                HStack(spacing: 3) {
                    ForEach(0..<max(controller.totalBoules, 0), id: \.self) { i in
                        let full = i < left
                        BouleIcon(set: set, size: 13)
                            .opacity(full ? 1 : 0.22)
                            .saturation(full ? 1 : 0)
                            .scaleEffect(full ? 1 : 0.8)
                    }
                }
                .animation(Motion.pop, value: left)
                .accessibilityLabel(app.t(.boulesLeft, left))
            }
        }
        .frame(maxWidth: .infinity, alignment: team == .a ? .leading : .trailing)
    }

    private func score(_ team: Team) -> some View {
        Text("\(controller.displayScore[team.rawValue])")
            .font(Typo.number(34))
            .foregroundStyle(.white)
            .contentTransition(.numericText(value: Double(controller.displayScore[team.rawValue])))
            .animation(Motion.pop, value: controller.displayScore[team.rawValue])
            .shadow(color: controller.turnTeam == team ? Palette.orange.opacity(0.6) : .clear, radius: 8)
    }
}

/// Roll, Half lob, High lob, Shot.
/// A small live view from above, centred on the jack: who is closest, at a glance.
/// Tapping it opens the full view from above.
struct JackLens: View {
    let controller: MatchController
    @Environment(AppModel.self) private var app
    private let diameter: CGFloat = 108

    var body: some View {
        Button {
            controller.showTopView = true
            SoundEngine.shared.play(.tape)
        } label: {
            TimelineView(.periodic(from: .now, by: 1.0 / 20)) { _ in
                Canvas { ctx, size in draw(ctx, size: size) }
            }
            .frame(width: diameter, height: diameter)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.75), lineWidth: 2))
            .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(app.t(.measureTitle))
        .accessibilityIdentifier("jackLens")
    }

    private func draw(_ ctx: GraphicsContext, size: CGSize) {
        let world = controller.world
        let look = TerrainLook.of(controller.terrain)
        ctx.fill(Path(ellipseIn: CGRect(origin: .zero, size: size)),
                 with: .radialGradient(Gradient(colors: [Color(hex: look.groundLight), Color(hex: look.ground)]),
                                       center: CGPoint(x: size.width / 2, y: size.height / 2), startRadius: 0, endRadius: size.width * 0.6))
        guard let jack = world.liveJack else { return }
        // Fit the boules within 1.2 m of the jack; never zoom closer than 40 cm.
        let near = world.liveBoules.map { $0.ground.distance(to: jack.ground) }.filter { $0 < 1.2 }
        let reach = max(0.4, (near.max() ?? 0) + 0.12)
        let scale = Double(size.width / 2) * 0.92 / reach
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        // Seen from the circle: further away is up the lens.
        func point(_ p: Vec2) -> CGPoint {
            CGPoint(x: c.x + CGFloat((p.x - jack.ground.x) * scale), y: c.y - CGFloat((p.y - jack.ground.y) * scale))
        }
        for k in stride(from: 0.25, through: reach, by: 0.25) {
            let r = CGFloat(k * scale)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                       with: .color(.white.opacity(0.22)), lineWidth: 1)
        }
        let closest = Dictionary(grouping: world.liveBoules.filter { $0.kind.team != nil }, by: { $0.kind.team! })
            .mapValues { $0.min { $0.ground.distance(to: jack.ground) < $1.ground.distance(to: jack.ground) }! }
        // Training and lessons have no rival: no point to hold.
        let scored = controller.config.mode.isMatch || controller.daily != nil
        let holderID = scored ? controller.holder.flatMap { closest[$0]?.id } : nil
        for b in world.liveBoules {
            guard let team = b.kind.team else { continue }
            let p = point(b.ground)
            let r = max(6.5, CGFloat(b.radius * scale))
            let rect = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
            ctx.fill(Path(ellipseIn: rect.offsetBy(dx: 0.8, dy: 1.4)), with: .color(.black.opacity(0.3)))
            let set = team == .a ? controller.playerSet : controller.rivalSet
            ctx.draw(Image(uiImage: BouleArt.icon(set, frame: 3)), in: rect)
            if b.id == holderID {
                ctx.stroke(Path(ellipseIn: rect.insetBy(dx: -3, dy: -3)), with: .color(Palette.amber), lineWidth: 2.2)
            }
        }
        let jr = max(3.5, CGFloat(jack.radius * scale))
        ctx.draw(Image(uiImage: BouleArt.jack), in: CGRect(x: c.x - jr, y: c.y - jr, width: 2 * jr, height: 2 * jr))
    }
}

/// In a lesson the throw is fixed: a chip with its name and the one thing to remember.
struct LessonChip: View {
    let lesson: Lesson
    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: 10) {
            StyleGlyph(style: lesson.style)
                .stroke(Palette.amber, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .frame(width: 30, height: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.t(lesson.style.nameKey))
                    .font(.system(.subheadline, design: .rounded).weight(.heavy))
                    .foregroundStyle(.white)
                Text(app.t(lesson.cueKey))
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            Image(systemName: "lock.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.orange.opacity(0.6), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lessonChip")
    }
}

struct StylePicker: View {
    @Binding var selection: ThrowStyle
    var jack: Bool
    @Environment(AppModel.self) private var app
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ThrowStyle.allCases.filter { !jack || $0 != .shot }) { s in
                let on = s == selection
                Button {
                    guard s != selection else { return }
                    withAnimation(Motion.button) { selection = s }
                    SoundEngine.shared.play(.tick)
                    Haptics.shared.play(.selection)
                } label: {
                    VStack(spacing: 3) {
                        StyleGlyph(style: s)
                            .stroke(on ? Palette.ink : Color.white, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: s == .shot ? [] : [3, 3]))
                            .frame(width: 34, height: 14)
                        Text(app.t(s.nameKey))
                            .font(.system(.caption, design: .rounded).weight(.heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(on ? Palette.ink : .white)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(LinearGradient(colors: [Palette.amber, Palette.orange], startPoint: .top, endPoint: .bottom))
                                .matchedGeometryEffect(id: "style", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("style.\(s.rawValue)")
            }
        }
        .padding(5)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
    }
}

/// The shape of each throw's flight.
struct StyleGlyph: Shape {
    let style: ThrowStyle

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        switch style {
        case .roll:
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        case .halfLob:
            p.addQuadCurve(to: CGPoint(x: r.midX + 4, y: r.maxY), control: CGPoint(x: r.minX + r.width * 0.3, y: r.minY + 2))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        case .highLob:
            p.addQuadCurve(to: CGPoint(x: r.maxX - 3, y: r.maxY), control: CGPoint(x: r.midX, y: r.minY - 12))
        case .shot:
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.midY + 3), control: CGPoint(x: r.midX, y: r.minY + 2))
        }
        return p
    }
}

/// How hard the pull is.
struct PowerMeter: View {
    let power: Double

    var body: some View {
        ZStack {
            Capsule().fill(.black.opacity(0.35)).frame(width: 220, height: 14)
            Capsule()
                .fill(LinearGradient(colors: [Palette.amber, Palette.orange, power > 0.85 ? Palette.danger : Palette.orangeDeep],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: max(14, 220 * power), height: 14)
                .frame(width: 220, alignment: .leading)
                .shadow(color: Palette.orange.opacity(0.6), radius: 8)
        }
        .overlay(alignment: .trailing) {
            Text("\(Int(power * 100))")
                .font(Typo.number(15))
                .foregroundStyle(.white)
                .offset(x: 40)
        }
        .accessibilityHidden(true)
    }
}

struct Breathing: ViewModifier {
    let active: Bool
    @State private var on = false

    func body(content: Content) -> some View {
        content
            .opacity(active && on ? 0.55 : 1)
            .onAppear {
                guard active else { return }
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { on = true }
            }
    }
}

struct ThinkingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Palette.amber)
                        .frame(width: 5, height: 5)
                        .offset(y: reduceMotion ? 0 : -3 * max(0, sin(t * 6 - Double(i) * 0.7)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The coin at the start of the match.
struct CoinToss: View {
    let winner: Team
    let startText: String
    let setA: BouleSet
    let setB: BouleSet
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start)
            let flip = reduceMotion ? 1 : smoothstep(t / 1.7)
            let turns = 6.0 + (winner == .a ? 0 : 0.5)
            let angle = flip * turns * 360
            let showingA = Int((angle + 90).truncatingRemainder(dividingBy: 360) / 180) == 0
            let lift = reduceMotion ? 0 : -sin(flip * .pi) * 120
            ZStack {
                Color.black.opacity(0.55).ignoresSafeArea()
                VStack(spacing: 22) {
                    Text(app.t(.toss))
                        .font(Typo.title(30))
                        .foregroundStyle(.white)
                    ZStack {
                        Circle()
                            .fill(LinearGradient(colors: [Color(hex: 0xFFE7A0), Palette.amber, Palette.orangeDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .overlay(Circle().strokeBorder(Color(hex: 0xA85A00), lineWidth: 5))
                            .frame(width: 130, height: 130)
                            .shadow(color: Palette.orange.opacity(0.6), radius: 20)
                        BouleIcon(set: showingA ? setA : setB, size: 70)
                    }
                    .rotation3DEffect(.degrees(angle), axis: (1, 0, 0))
                    .offset(y: lift)
                    Text(t > 1.75 ? startText : " ")
                        .font(.system(.title3, design: .rounded).weight(.heavy))
                        .foregroundStyle(Palette.amber)
                        .opacity(smoothstep((t - 1.75) / 0.3))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct PassDeviceView: View {
    let name: String
    let set: BouleSet
    let onReady: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark).ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "iphone.and.arrow.forward")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundStyle(Palette.amber)
                BouleIcon(set: set, size: 64)
                Text(app.t(.passDevice, name))
                    .font(Typo.title(26))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Button(app.t(.passReady), action: onReady)
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(maxWidth: 300)
                    .accessibilityIdentifier("passReady")
            }
            .padding(30)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onReady)
    }
}

struct PauseView: View {
    let controller: MatchController
    @Environment(AppModel.self) private var app
    @State private var confirm: Confirm?

    private enum Confirm: Identifiable {
        case restart, abandon
        var id: Self { self }
    }

    /// What the mode is about, in a line or two.
    private var rulesText: String {
        switch controller.config.mode {
        case let .training(w): return app.t(w.noteKey)
        case let .lesson(l): return app.t(l.exerciseKey)
        case .daily:
            guard let d = controller.daily else { return app.t(.dailyNote) }
            return "\(app.t(app.daily.objective == .scoreTwo ? .scoreTwo : .takePoint)) · \(app.t(.boulesLeft, d.remaining))"
        default:
            return controller.rules.target == 1 ? app.t(.pauseRulesOneEnd) : app.t(.pauseRulesMatch, controller.rules.target)
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(spacing: 12) {
                Text(app.t(.pause))
                    .font(Typo.title(30))
                    .foregroundStyle(Palette.text)
                if controller.config.mode.isMatch {
                    Text("\(controller.displayScore[0]) – \(controller.displayScore[1])")
                        .font(Typo.number(22))
                        .foregroundStyle(Palette.secondaryText)
                }
                Text(rulesText)
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(Palette.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
                Button(app.t(.resume)) {
                    controller.paused = false
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("resume")
                Button(app.t(.leave)) {
                    controller.save()
                    controller.stop()
                    app.goHome()
                }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier("leave")
                HStack(spacing: 10) {
                    Button(app.t(.restart)) { confirm = .restart }
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier("restart")
                    Button(app.t(.settings)) { app.showSettings = true }
                        .buttonStyle(SecondaryButtonStyle())
                }
                Button(app.t(.abandon)) { confirm = .abandon }
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundStyle(Palette.danger)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("abandon")
            }
            .padding(24)
            .frame(maxWidth: 360)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Palette.surface))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Palette.surfaceStroke, lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 30, y: 12)
            .padding(30)
        }
        .confirmationDialog(confirm == .restart ? app.t(.restartConfirm) : app.t(.abandonConfirm),
                            isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            titleVisibility: .visible, presenting: confirm) { which in
            Button(which == .restart ? app.t(.restart) : app.t(.abandon), role: .destructive) {
                controller.stop()
                if which == .restart {
                    var c = controller.config.again()
                    if case .daily = c.mode { c.seed = controller.config.seed }
                    app.start(c)
                } else {
                    app.clearSavedMatch()
                    app.goHome()
                }
            }
            Button(app.t(.cancel), role: .cancel) {}
        } message: { _ in
            Text(app.t(.progressLost))
        }
        .sheet(isPresented: Binding(get: { app.showSettings }, set: { app.showSettings = $0 })) {
            SettingsView()
                .environment(app)
                .preferredColorScheme(app.settings.appearance.colorScheme)
        }
    }
}

/// The view from above, with rings every 10 cm.
struct TopView: View {
    let controller: MatchController
    @Environment(AppModel.self) private var app

    var body: some View {
        let world = controller.world
        let list = controller.distances()
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.45).ignoresSafeArea()
                .onTapGesture { controller.showTopView = false }
            VStack(spacing: 14) {
                HStack {
                    Text(app.t(.measureTitle)).font(Typo.heading).foregroundStyle(Palette.text)
                    Spacer()
                    Button {
                        controller.showTopView = false
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(IconButtonStyle(size: 36))
                    .accessibilityLabel(app.t(.close))
                    .accessibilityIdentifier("closeTopView")
                }
                if let jack = world.liveJack {
                    let farthest = min(2.0, max(0.4, (list.map { $0.1 }.max() ?? 0.4) + 0.12))
                    Canvas { ctx, size in
                        let c = CGPoint(x: size.width / 2, y: size.height / 2)
                        let scale = min(size.width, size.height) / 2 / farthest
                        let look = TerrainLook.of(controller.terrain)
                        ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 18), with: .color(Color(hex: look.ground)))
                        var r = 0.1
                        while r <= farthest {
                            let rr = r * scale
                            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)),
                                       with: .color(.white.opacity(r.truncatingRemainder(dividingBy: 0.5) < 0.01 ? 0.5 : 0.2)), lineWidth: 1)
                            r += 0.1
                        }
                        for b in world.liveBoules {
                            let p = CGPoint(x: c.x + (b.ground.x - jack.ground.x) * scale, y: c.y - (b.ground.y - jack.ground.y) * scale)
                            let br = max(7, b.radius * scale)
                            let set = b.kind.team == .a ? controller.playerSet : controller.rivalSet
                            ctx.draw(Image(uiImage: BouleArt.icon(set)), in: CGRect(x: p.x - br, y: p.y - br, width: br * 2, height: br * 2))
                        }
                        let jr = max(4, jack.radius * scale)
                        ctx.draw(Image(uiImage: BouleArt.jack), in: CGRect(x: c.x - jr, y: c.y - jr, width: jr * 2, height: jr * 2))
                    }
                    .frame(height: 260)
                    .accessibilityHidden(true)
                    VStack(spacing: 6) {
                        ForEach(Array(list.prefix(6).enumerated()), id: \.offset) { i, item in
                            let team = item.0.kind.team ?? .a
                            HStack(spacing: 10) {
                                BouleIcon(set: team == .a ? controller.playerSet : controller.rivalSet, size: 20)
                                Text(controller.name(team))
                                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                    .foregroundStyle(Palette.text)
                                if i == 0 {
                                    Text(app.t(.closest))
                                        .font(Typo.caption)
                                        .foregroundStyle(Palette.ink)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Capsule().fill(Palette.amber))
                                }
                                Spacer()
                                Text(app.t(.centimetres, String(format: item.1 < 0.1 ? "%.1f" : "%.0f", locale: app.lang.locale, item.1 * 100)))
                                    .font(Typo.number(16))
                                    .foregroundStyle(i == 0 ? Palette.accentText : Palette.secondaryText)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: 520)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Palette.surface))
            .padding(.horizontal, 12)
            .padding(.bottom, 24)
        }
    }
}

struct ResultView: View {
    let result: MatchResult
    let controller: MatchController
    @Environment(\.requestReview) private var requestReview
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            if result.won && !reduceMotion {
                Confetti().ignoresSafeArea().allowsHitTesting(false)
            }
            ScrollView {
                VStack(spacing: 16) {
                    Image(systemName: result.won ? (result.fanny ? "medal.fill" : "trophy.fill") : "flag.fill")
                        .font(.system(size: 52, weight: .bold))
                        .foregroundStyle(result.won ? LinearGradient(colors: [Palette.amber, Palette.orangeDeep], startPoint: .top, endPoint: .bottom)
                                                    : LinearGradient(colors: [Palette.secondaryText, Palette.faintText], startPoint: .top, endPoint: .bottom))
                        .shadow(color: result.won ? Palette.orange.opacity(0.6) : .clear, radius: 18)
                        .scaleEffect(shown || reduceMotion ? 1 : 0.4)
                        .animation(Motion.pop.delay(0.1), value: shown)
                    Text(result.title)
                        .font(Typo.title(36))
                        .foregroundStyle(Palette.text)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("resultTitle")
                    Text(result.subtitle)
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundStyle(Palette.accentText)
                        .multilineTextAlignment(.center)
                    if result.fanny {
                        Text(app.t(.fannyNote))
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundStyle(Palette.secondaryText)
                    }
                    if let stars = result.stars {
                        StarsView(count: stars, size: 30)
                    }
                    VStack(spacing: 8) {
                        ForEach(Array(result.stats.enumerated()), id: \.offset) { _, row in
                            HStack {
                                Text(row.0).font(.system(.subheadline, design: .rounded)).foregroundStyle(Palette.secondaryText)
                                Spacer()
                                Text(row.1).font(Typo.number(17)).foregroundStyle(Palette.text)
                            }
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.chrome2.opacity(0.6)))
                    ForEach(result.newSets) { set in
                        HStack(spacing: 12) {
                            BouleIcon(set: set, size: 40)
                            Text(app.t(.newSet, app.t(set.nameKey)))
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                                .foregroundStyle(Palette.text)
                            Spacer()
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.orange, lineWidth: 1.5))
                    }
                    if let next = result.nextRound {
                        Button(app.t(.nextRound)) {
                            let r = Tournament.rounds[next]
                            app.start(MatchConfig(mode: .tournament(next), format: .singles, terrain: r.terrain, target: Tournament.target,
                                                  playerSet: app.progress.selected, seed: app.newSeed()))
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("nextRound")
                    } else if let lesson = result.nextLesson {
                        Button(app.t(.nextLesson)) {
                            app.startLesson(lesson)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("nextLesson")
                        Button(app.t(.again)) {
                            app.start(again())
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier("again")
                    } else {
                        Button(app.t(.again)) {
                            app.start(again())
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("again")
                    }
                    if case let .daily(day) = controller.config.mode {
                        DailyShareButton(play: DailyPlay(day: day))
                    }
                    Button(app.t(.home)) {
                        app.goHome()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("home")
                }
                .padding(24)
                .frame(maxWidth: 420)
                .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Palette.surface))
                .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Palette.surfaceStroke, lineWidth: 1))
                .shadow(color: .black.opacity(0.4), radius: 30, y: 14)
                .padding(24)
                .scaleEffect(shown || reduceMotion ? 1 : 0.92)
                .opacity(shown ? 1 : 0)
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
            }
        }
        .onAppear {
            withAnimation(Motion.surface) { shown = true }
        }
        .task {
            // After a win against a rival, once it has been enjoyed for a moment.
            guard result.won, controller.config.mode.isMatch, controller.config.mode != .twoPlayers else { return }
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, app.takeReviewRequest() else { return }
            requestReview()
        }
    }

    private func again() -> MatchConfig {
        switch controller.config.mode {
        case .daily:
            return controller.config.again().withSeed(controller.config.seed)
        case .tournament:
            let round = app.progress.tournamentRound ?? 0
            let r = Tournament.rounds[round]
            return MatchConfig(mode: .tournament(round), format: .singles, terrain: r.terrain, target: Tournament.target,
                               playerSet: app.progress.selected, seed: app.newSeed())
        default:
            var c = controller.config.again()
            c.playerSet = app.progress.selected
            return c
        }
    }
}

extension MatchConfig {
    func withSeed(_ s: UInt64) -> MatchConfig {
        var c = self
        c.seed = s
        return c
    }
}

/// Confetti in the identity colours.
struct Confetti: View {
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start)
            Canvas { ctx, size in
                var rng = SeededRandom(seed: 12)
                let colors: [Color] = [Palette.orange, Palette.amber, .white, Palette.orangeDeep, Color(hex: 0xE2E8F0)]
                for _ in 0..<110 {
                    let x0 = rng.range(0, Double(size.width))
                    let delay = rng.range(0, 1.2)
                    let speed = rng.range(140, 320)
                    let sway = rng.range(10, 40)
                    let spin = rng.range(2, 8)
                    let color = colors[rng.int(0, colors.count - 1)]
                    let tt = t - delay
                    guard tt > 0 else { continue }
                    let y = -20 + tt * speed
                    guard y < Double(size.height) + 20 else { continue }
                    let x = x0 + sin(tt * 2 + x0) * sway
                    var c = ctx
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(tt * spin))
                    c.scaleBy(x: 1, y: abs(cos(tt * spin * 0.7)) + 0.2)
                    c.fill(Path(CGRect(x: -4, y: -2.5, width: 8, height: 5)), with: .color(color))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
