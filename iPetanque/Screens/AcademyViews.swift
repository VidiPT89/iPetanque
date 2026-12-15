import SwiftUI

/// The academy: the four throws, one lesson each.
struct AcademyView: View {
    @Environment(AppModel.self) private var app
    @State private var shown = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text(app.t(.academyIntro))
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(Palette.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .cascade(0, shown: shown)
                ForEach(Array(Lesson.allCases.enumerated()), id: \.element) { i, lesson in
                    let best = app.progress.lessons[lesson.rawValue] ?? 0
                    Button {
                        app.path.append(.lesson(lesson))
                    } label: {
                        HStack(spacing: 14) {
                            ZStack(alignment: .topLeading) {
                                ThrowDiagram(lesson: lesson, animated: false)
                                Text("\(i + 1)")
                                    .font(Typo.number(13))
                                    .foregroundStyle(Palette.ink)
                                    .frame(width: 22, height: 22)
                                    .background(Circle().fill(Palette.amber))
                                    .padding(6)
                            }
                            .frame(width: 104, height: 78)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(app.t(lesson.style.nameKey)).font(Typo.heading).foregroundStyle(Palette.text)
                                if app.lang != .fr {
                                    Text(lesson.frenchName)
                                        .font(.system(.caption, design: .serif).italic())
                                        .foregroundStyle(Palette.accentText)
                                }
                                Text(app.t(lesson.cueKey))
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundStyle(Palette.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack {
                                    StarsView(count: Lesson.stars(for: best), size: 13)
                                    Spacer()
                                    if best > 0 {
                                        Text(app.t(.best, best))
                                            .font(Typo.caption)
                                            .foregroundStyle(Palette.accentText)
                                    }
                                }
                            }
                            Image(systemName: "chevron.right").foregroundStyle(Palette.faintText)
                        }
                        .card(padding: 14, radius: 22)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("lesson.\(lesson.rawValue)")
                    .cascade(i + 1, shown: shown)
                }
                Text("\(app.t(.stars))\(app.lang.colon)\(app.progress.academyStars) / \(Lesson.allCases.count * 3)")
                    .font(Typo.label)
                    .foregroundStyle(Palette.secondaryText)
                    .padding(.top, 6)
            }
            .padding(20)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(ChromeBackground())
        .navigationTitle(app.t(.academy))
        .onAppear { shown = true }
    }
}

/// One lesson: when to use the throw, how it is done, and the exercise.
struct LessonView: View {
    let lesson: Lesson
    @Environment(AppModel.self) private var app
    @State private var shown = false

    var body: some View {
        let best = app.progress.lessons[lesson.rawValue] ?? 0
        ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    ThrowDiagram(lesson: lesson, animated: true)
                        .frame(height: 170)
                    HStack(alignment: .firstTextBaseline) {
                        Text(app.t(lesson.style.nameKey))
                            .font(Typo.title(28))
                            .foregroundStyle(Palette.text)
                        if app.lang != .fr {
                            Text(lesson.frenchName)
                                .font(.system(.body, design: .serif).italic())
                                .foregroundStyle(Palette.accentText)
                        }
                        Spacer()
                        StarsView(count: Lesson.stars(for: best), size: 16)
                    }
                    Text(app.t(lesson.cueKey))
                        .font(Typo.label)
                        .foregroundStyle(Palette.secondaryText)
                }
                .card()
                .cascade(0, shown: shown)

                section(.lessonWhen, lesson.whenKey, icon: "questionmark.circle.fill")
                    .cascade(1, shown: shown)
                section(.lessonHow, lesson.howKey, icon: "hand.raised.fill")
                    .cascade(2, shown: shown)

                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: app.t(.lessonExercise))
                    Text(app.t(lesson.exerciseKey))
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(app.t(lesson == .shot ? .lessonScoringShot : .lessonScoringPoint))
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Label(app.t(lesson.terrain.nameKey), systemImage: "mappin.and.ellipse")
                        Spacer()
                        Text(app.t(.throwOf, Lesson.attempts, Lesson.attempts))
                    }
                    .font(Typo.caption)
                    .foregroundStyle(Palette.accentText)
                    if best > 0 {
                        Text(app.t(.best, best) + " / \(Lesson.maxPoints)")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.secondaryText)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
                .cascade(3, shown: shown)

                Button(app.t(.startLesson)) {
                    app.startLesson(lesson)
                }
                .buttonStyle(PrimaryButtonStyle(tall: true))
                .accessibilityIdentifier("startLesson")
                .cascade(4, shown: shown)
            }
            .padding(20)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(ChromeBackground())
        .navigationTitle(app.t(.academy))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { shown = true }
    }

    private func section(_ title: L10n.Key, _ body: L10n.Key, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(app.t(title), systemImage: icon)
                .font(Typo.heading)
                .foregroundStyle(Palette.text)
            Text(app.t(body))
                .font(.system(.body, design: .rounded))
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// The throw seen from the side: the flight, where it lands and how far it rolls.
struct ThrowDiagram: View {
    let lesson: Lesson
    var animated: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where the boule lands, as a share of the way to the jack.
    private var landing: Double {
        switch lesson {
        case .roll: return 0.18
        case .halfLob: return 0.5
        case .highLob: return 0.86
        case .shot: return 1
        }
    }

    var body: some View {
        let look = TerrainLook.of(lesson.terrain)
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x1B2236), Color(hex: 0x2B3550)], startPoint: .top, endPoint: .bottom))
            if animated && !reduceMotion {
                TimelineView(.animation) { context in
                    canvas(time: context.date.timeIntervalSinceReferenceDate, look: look)
                }
            } else {
                canvas(time: nil, look: look)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityHidden(true)
    }

    private func canvas(time: Double?, look: TerrainLook) -> some View {
        Canvas { ctx, size in
            let groundY = size.height * 0.78
            let left = size.width * 0.08, right = size.width * 0.9
            let span = right - left
            ctx.fill(Path(CGRect(x: 0, y: groundY, width: size.width, height: size.height - groundY)),
                     with: .linearGradient(Gradient(colors: [Color(hex: look.groundLight), Color(hex: look.ground)]),
                                           startPoint: CGPoint(x: 0, y: groundY), endPoint: CGPoint(x: 0, y: size.height)))

            // The flight: y(x) = h + x·tanθ − (h + L·tanθ)·x²/L², in units of the distance to the jack.
            let style = lesson.style
            let h = style.releaseHeight / 7
            let t = tan(style.elevation)
            let L = landing
            let flightY: (Double) -> Double = { x in h + x * t - (h + L * t) * x * x / (L * L) }
            let peak = stride(from: 0.0, through: L, by: L / 40).map(flightY).max() ?? h
            let vScale = min(Double(groundY) * 0.78 / max(peak, 0.01), Double(span) * 3)
            let r = max(4, size.height * 0.045)
            func point(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: left + CGFloat(x) * span, y: groundY - CGFloat(y * vScale) - (y > 0 ? 0 : 0))
            }
            let stop = lesson == .shot ? 1.0 : 0.97

            // Guards and the target.
            if lesson == .highLob {
                for dx in [0.0, 0.03] {
                    drawBoule(ctx, at: CGPoint(x: left + CGFloat(0.74 + dx) * span, y: groundY - r), r: r, color: Color(hex: 0x5B6170))
                }
            }

            var arc = Path()
            arc.move(to: point(0, h))
            for k in 1...40 {
                let x = L * Double(k) / 40
                arc.addLine(to: point(x, max(0, flightY(x))))
            }
            ctx.stroke(arc, with: .color(Palette.amber.opacity(0.9)),
                       style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [5, 5]))
            if lesson != .shot {
                var rollPath = Path()
                rollPath.move(to: point(L, 0))
                rollPath.addLine(to: point(stop, 0))
                ctx.stroke(rollPath.offsetBy(dx: 0, dy: -1), with: .color(Palette.orange), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                // The landing mark.
                let m = point(L, 0)
                ctx.fill(Path(ellipseIn: CGRect(x: m.x - 7, y: m.y - 2, width: 14, height: 4)), with: .color(.white.opacity(0.5)))
            }

            // The jack, and the boule to strike in the shot.
            let jackX = left + span
            let jackR = r * 0.45
            if lesson == .shot {
                ctx.fill(Path(ellipseIn: CGRect(x: jackX + r * 1.6 - jackR, y: groundY - 2 * jackR, width: 2 * jackR, height: 2 * jackR)),
                         with: .color(Palette.orange))
            } else {
                ctx.fill(Path(ellipseIn: CGRect(x: jackX + r - jackR, y: groundY - 2 * jackR, width: 2 * jackR, height: 2 * jackR)),
                         with: .color(Palette.orange))
            }

            // The moving boule.
            let cycle = 3.4
            let phase = time.map { $0.truncatingRemainder(dividingBy: cycle) / cycle } ?? 1
            let flightShare = lesson == .shot ? 0.45 : 0.25 + 0.3 * L
            let rollShare = lesson == .shot ? 0.0 : 0.3
            var pos: CGPoint
            var targetOffset: CGFloat = 0
            if phase < flightShare {
                let x = L * phase / flightShare
                pos = point(x, max(0, flightY(x)))
                pos.y -= r
            } else if phase < flightShare + rollShare {
                let u = (phase - flightShare) / rollShare
                let eased = 1 - (1 - u) * (1 - u)
                pos = point(L + (stop - L) * eased, 0)
                pos.y -= r
            } else {
                pos = point(stop, 0)
                pos.y -= r
                if lesson == .shot {
                    targetOffset = CGFloat(min(1, (phase - flightShare) / 0.2)) * span * 0.12
                }
            }
            if lesson == .shot {
                let hit = time == nil ? span * 0.12 : targetOffset
                drawBoule(ctx, at: CGPoint(x: jackX + hit, y: groundY - r), r: r, color: Color(hex: 0x5B6170))
            }
            drawBoule(ctx, at: pos, r: r, color: Color(hex: 0xC9CED6))
        }
    }

    private func drawBoule(_ ctx: GraphicsContext, at p: CGPoint, r: CGFloat, color: Color) {
        let rect = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
        ctx.fill(Path(ellipseIn: rect),
                 with: .radialGradient(Gradient(colors: [.white, color, color.opacity(0.7)]),
                                       center: CGPoint(x: p.x - r * 0.35, y: p.y - r * 0.4), startRadius: 0, endRadius: r * 1.4))
    }
}

extension Lesson {
    var cueKey: L10n.Key {
        switch self {
        case .roll: return .rollCue
        case .halfLob: return .halfLobCue
        case .highLob: return .highLobCue
        case .shot: return .shotCue
        }
    }

    var whenKey: L10n.Key {
        switch self {
        case .roll: return .rollWhen
        case .halfLob: return .halfLobWhen
        case .highLob: return .highLobWhen
        case .shot: return .shotWhen
        }
    }

    var howKey: L10n.Key {
        switch self {
        case .roll: return .rollHow
        case .halfLob: return .halfLobHow
        case .highLob: return .highLobHow
        case .shot: return .shotHow
        }
    }

    var exerciseKey: L10n.Key {
        switch self {
        case .roll: return .rollExercise
        case .halfLob: return .halfLobExercise
        case .highLob: return .highLobExercise
        case .shot: return .shotExercise
        }
    }
}
