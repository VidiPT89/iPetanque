import SwiftUI

/// The short opening: a steel boule rolls in, strikes the orange jack with a clink and a puff of dust,
/// the logo springs up with a glint, the authorship lines fade in, then it opens onto the home screen.
struct IntroView: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var app
    @State private var clock = IntroClock()
    @State private var exitAt: Double?
    @State private var done = false
    @State private var struck = false

    private let hitAt = 0.95
    private let titleAt = 1.2
    private let creditsAt = 1.85
    private let naturalExit = 3.3
    private let exitLength = 0.55

    var body: some View {
        TimelineView(.animation(paused: done)) { timeline in
            let t = clock.time(at: timeline.date)
            GeometryReader { geo in
                content(t: t, size: geo.size)
            }
            .onChange(of: t >= finishTime) { _, over in
                if over { finish() }
            }
            .onChange(of: !reduceMotion && t >= hitAt) { _, hit in
                if hit && !struck {
                    struck = true
                    SoundEngine.shared.play(.wood(strength: 0.18))
                    SoundEngine.shared.play(.land(.square, strength: 1.5))
                    Haptics.shared.play(.light)
                }
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { skip() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text(app.t(.skip))) { skip() }
        .accessibilityIdentifier("intro")
    }

    private var exitStart: Double { exitAt ?? (reduceMotion ? 2.4 : naturalExit) }
    private var finishTime: Double { exitStart + (reduceMotion ? 0.35 : exitLength) }

    private func skip() {
        let t = clock.elapsed
        if exitAt == nil && t < exitStart { exitAt = t }
    }

    private func finish() {
        guard !done else { return }
        done = true
        onFinish()
    }

    @ViewBuilder
    private func content(t: Double, size: CGSize) -> some View {
        let exitP = smoothstep((t - exitStart) / (reduceMotion ? 0.35 : exitLength))
        let fade = reduceMotion ? smoothstep(t / 0.4) : 1
        let groundY = size.height * 0.46
        let r = min(size.width, size.height) * 0.075
        ZStack {
            Palette.ink
            RadialGradient(colors: [Palette.orange.opacity(0.22), .clear], center: UnitPoint(x: 0.5, y: 0.46),
                           startRadius: 4, endRadius: size.width * 0.8)
                .opacity(reduceMotion ? fade : smoothstep((t - 0.9) / 0.6))
            Canvas { ctx, _ in
                if reduceMotion {
                    drawStill(ctx, size: size, groundY: groundY, r: r)
                } else {
                    drawScene(ctx, t: t, size: size, groundY: groundY, r: r)
                }
            }
            .opacity(fade)
            VStack(spacing: 0) {
                Spacer().frame(height: groundY + r * 1.6)
                logo(t: t, size: size)
                    .opacity(reduceMotion ? fade : 1)
                Text("Petanca")
                    .font(.system(size: min(18, size.width * 0.045), weight: .heavy, design: .rounded).smallCaps())
                    .tracking(3)
                    .foregroundStyle(Palette.amber)
                    .opacity(reduceMotion ? fade : smoothstep((t - titleAt - 0.55) / 0.35))
                    .padding(.top, 10)
                    .accessibilityHidden(true)
                Spacer()
                credits
                    .opacity(reduceMotion ? fade : smoothstep((t - creditsAt) / 0.55))
                    .offset(y: reduceMotion ? 0 : (1 - smoothstep((t - creditsAt) / 0.55)) * 10)
                    .padding(.bottom, max(44, size.height * 0.08))
            }
            .frame(maxWidth: .infinity)
        }
        // The camera comes down onto the terrain.
        .scaleEffect(reduceMotion ? 1 : 1 + 0.18 * exitP, anchor: UnitPoint(x: 0.5, y: 0.46))
        .opacity(1 - exitP)
    }

    /// The app icon springs up just after the strike, then a glint runs across it.
    private func logo(t: Double, size: CGSize) -> some View {
        let side = min(170, size.width * 0.42, size.height * 0.19)
        let p = reduceMotion ? 1 : smoothstep((t - titleAt) / 0.5)
        let pop = reduceMotion ? 1 : Self.easeOutBack(p)
        let glint = reduceMotion ? 1.2 : (t - titleAt - 0.45) / 0.7
        let shape = RoundedRectangle(cornerRadius: side * 0.2237, style: .continuous)
        return AppLogo(size: side)
            .overlay(
                LinearGradient(colors: [.clear, .white.opacity(0.55), .clear],
                               startPoint: UnitPoint(x: glint - 0.25, y: glint - 0.45),
                               endPoint: UnitPoint(x: glint + 0.05, y: glint - 0.15))
                    .blendMode(.screen)
                    .clipShape(shape)
                    .allowsHitTesting(false)
            )
            .shadow(color: Palette.orange.opacity(0.35 * p), radius: 26)
            .scaleEffect(0.6 + 0.4 * pop)
            .offset(y: (1 - p) * 24)
            .opacity(reduceMotion ? 1 : p)
    }

    /// Overshoots a little before settling.
    private static func easeOutBack(_ x: Double) -> Double {
        let c1 = 1.70158, c3 = c1 + 1
        return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2)
    }

    private var credits: some View {
        VStack(spacing: 7) {
            Text(L10n.developedBy)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(Palette.whitewash)
            Text(L10n.website)
                .font(.system(.footnote, design: .rounded).weight(.medium))
                .foregroundStyle(Palette.amber)
            Text(L10n.github)
                .font(.system(.footnote, design: .rounded).weight(.medium))
                .foregroundStyle(Palette.amber)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
    }

    // MARK: Drawing

    private func drawStill(_ ctx: GraphicsContext, size: CGSize, groundY: CGFloat, r: CGFloat) {
        drawGround(ctx, size: size, groundY: groundY, alpha: 1)
        let jackX = size.width * 0.62
        drawShadow(ctx, x: jackX, groundY: groundY, r: r * 0.42)
        drawImage(ctx, BouleArt.jack, x: jackX, y: groundY - r * 0.42, r: r * 0.42, rotation: 0)
        drawShadow(ctx, x: size.width * 0.44, groundY: groundY, r: r)
        drawImage(ctx, BouleArt.icon(.double), x: size.width * 0.44, y: groundY - r, r: r, rotation: 0)
    }

    private func drawScene(_ ctx: GraphicsContext, t: Double, size: CGSize, groundY: CGFloat, r: CGFloat) {
        drawGround(ctx, size: size, groundY: groundY, alpha: smoothstep(t / 0.4))
        let jr = r * 0.42
        let jackStart = size.width * 0.56
        let stopX = jackStart - r - jr - 1
        // The boule: rolls in from the left, slowing, and stops when it strikes the jack.
        let x0 = -r * 2
        let p = clamp(t / hitAt, 0, 1)
        let eased = 1 - pow(1 - p, 1.6)
        var bx = x0 + (stopX - x0) * CGFloat(eased)
        if t > hitAt {
            // A small rebound after the strike.
            let k = clamp((t - hitAt) / 0.4, 0, 1)
            bx = stopX - CGFloat(sin(k * .pi)) * r * 0.05
        }
        let roll = Double(bx - x0) / Double(r)
        // The jack: struck, it rolls on and stops.
        var jx = jackStart
        var jrot = 0.0
        if t > hitAt {
            let k = clamp((t - hitAt) / 1.1, 0, 1)
            let e = 1 - pow(1 - k, 2.4)
            jx = jackStart + CGFloat(e) * size.width * 0.16
            jrot = Double(jx - jackStart) / Double(jr)
        }
        drawShadow(ctx, x: jx, groundY: groundY, r: jr)
        drawImage(ctx, BouleArt.jack, x: jx, y: groundY - jr, r: jr, rotation: jrot)
        drawShadow(ctx, x: bx, groundY: groundY, r: r)
        let frame = Int((roll / (2 * .pi) * Double(BouleArt.rollFrames)).rounded(.down))
        drawBoule(ctx, x: bx, y: groundY - r, r: r, frame: frame)

        // A clink: a short flash and a puff of dust.
        let d = (t - hitAt) / 0.9
        if d > 0 && d < 1 {
            var flash = ctx
            flash.opacity = max(0, 1 - d * 4)
            let fx = stopX + r
            let fr = r * CGFloat(0.4 + d * 1.2)
            flash.fill(Path(ellipseIn: CGRect(x: fx - fr, y: groundY - r - fr, width: fr * 2, height: fr * 2)),
                       with: .radialGradient(Gradient(colors: [.white, Palette.amber.opacity(0.5), .clear]),
                                             center: CGPoint(x: fx, y: groundY - r), startRadius: 0, endRadius: fr))
            var rng = SeededRandom(seed: 41)
            for _ in 0..<22 {
                let a = rng.range(.pi, 2 * .pi)
                let v = rng.range(0.5, 1.6)
                let dist = r * CGFloat(v * (1 - pow(1 - d, 2))) * 1.6
                let px = fx + CGFloat(cos(a)) * dist
                let py = groundY + CGFloat(sin(a)) * dist * 0.5 + CGFloat(d * d) * r * 0.5
                let s = r * CGFloat(0.05 + 0.06 * rng.unit()) * CGFloat(1 + d)
                ctx.fill(Path(ellipseIn: CGRect(x: px - s, y: py - s, width: s * 2, height: s * 2)),
                         with: .color(Color(hex: 0xD9B98C, opacity: 0.75 * (1 - d))))
            }
        }
    }

    private func drawGround(_ ctx: GraphicsContext, size: CGSize, groundY: CGFloat, alpha: Double) {
        var g = ctx
        g.opacity = alpha
        let rect = CGRect(x: 0, y: groundY - 2, width: size.width, height: size.height * 0.06)
        g.fill(Path(rect), with: .linearGradient(Gradient(colors: [Color(hex: 0xB98F5E, opacity: 0.0), Color(hex: 0xB98F5E, opacity: 0.25), .clear]),
                                                 startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: rect.maxY)))
        g.fill(Path(CGRect(x: size.width * 0.08, y: groundY, width: size.width * 0.84, height: 1)),
               with: .linearGradient(Gradient(colors: [.clear, Palette.orange.opacity(0.55), .clear]),
                                     startPoint: CGPoint(x: size.width * 0.08, y: groundY), endPoint: CGPoint(x: size.width * 0.92, y: groundY)))
    }

    private func drawShadow(_ ctx: GraphicsContext, x: CGFloat, groundY: CGFloat, r: CGFloat) {
        ctx.fill(Path(ellipseIn: CGRect(x: x - r * 1.1, y: groundY - r * 0.18, width: r * 2.2, height: r * 0.42)),
                 with: .radialGradient(Gradient(colors: [.black.opacity(0.7), .clear]), center: CGPoint(x: x, y: groundY),
                                       startRadius: 0, endRadius: r * 1.1))
    }

    private func drawImage(_ ctx: GraphicsContext, _ image: UIImage, x: CGFloat, y: CGFloat, r: CGFloat, rotation: Double) {
        var c = ctx
        c.translateBy(x: x, y: y)
        c.rotate(by: .radians(rotation))
        c.draw(Image(uiImage: image), in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
    }

    private func drawBoule(_ ctx: GraphicsContext, x: CGFloat, y: CGFloat, r: CGFloat, frame: Int) {
        let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
        ctx.draw(Image(uiImage: BouleArt.base(.double)), in: rect)
        if let g = BouleArt.grooves(.double, frame: frame) {
            var c = ctx
            c.translateBy(x: x, y: y)
            c.rotate(by: .radians(.pi / 2))
            c.draw(Image(uiImage: g), in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
        }
        var h = ctx
        h.blendMode = .screen
        h.draw(Image(uiImage: BouleArt.highlight), in: rect)
    }
}

/// Time since the intro began, ignoring stalls (such as the first frames while the app finishes launching),
/// so no part of the animation is skipped.
final class IntroClock {
    private(set) var elapsed = 0.0
    private var last: Date?

    func time(at date: Date) -> Double {
        if let last { elapsed += min(max(0, date.timeIntervalSince(last)), 1.0 / 30) }
        last = date
        return elapsed
    }
}
