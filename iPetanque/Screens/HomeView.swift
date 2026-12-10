import SwiftUI
import SpriteKit

struct HomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var shown = false
    @State private var carousel: TerrainKind?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                LiveTerrainView(terrain: app.progress.terrain, set: app.progress.selected, animate: app.introFinished && app.activeMatch == nil)
                    .id(app.progress.terrain)
                    .transition(.opacity)
                    .frame(height: geo.size.height * 0.62 + geo.safeAreaInsets.top)
                    .ignoresSafeArea()
                LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0), .init(color: .clear, location: 0.2),
                                       .init(color: .clear, location: 0.38), .init(color: Palette.chrome, location: 0.62)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        header
                            .cascade(0, shown: shown)
                        Spacer(minLength: max(60, geo.size.height * 0.2))
                        terrainCarousel(width: geo.size.width)
                            .cascade(1, shown: shown)
                        VStack(spacing: 14) {
                            if app.savedMatch != nil {
                                continueCard
                                    .cascade(2, shown: shown)
                            }
                            Button {
                                app.quickPlay()
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "play.fill")
                                    Text(app.t(.play))
                                }
                            }
                            .buttonStyle(PrimaryButtonStyle(tall: true))
                            .accessibilityIdentifier("play")
                            .cascade(3, shown: shown)
                            modes
                            footer
                                .cascade(9, shown: shown)
                            Text(app.t(.origin))
                                .font(.system(.footnote, design: .rounded))
                                .foregroundStyle(Palette.secondaryText)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 8)
                                .padding(.horizontal, 12)
                                .cascade(10, shown: shown)
                        }
                        .padding(.horizontal, 20)
                        .frame(maxWidth: 620)
                    }
                    .padding(.bottom, 30)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .background(Palette.chrome.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            carousel = app.progress.terrain
            SoundEngine.shared.setAmbience(app.progress.terrain)
            if app.introFinished { shown = true }
        }
        .onChange(of: app.introFinished) { _, done in
            if done { shown = true }
        }
        .onChange(of: app.activeMatch) { _, m in
            if m == nil { SoundEngine.shared.setAmbience(app.progress.terrain) }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            AppLogo(size: 62)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Wordmark(size: 38, color: .white)
                    .shadow(color: .black.opacity(0.4), radius: 10, y: 3)
                Text("Petanca")
                    .font(.system(.caption, design: .rounded).weight(.heavy).smallCaps())
                    .tracking(2)
                    .foregroundStyle(Palette.amber)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(.black.opacity(0.45)))
                    .accessibilityHidden(true)
                Text(app.t(.tagline))
                    .font(.system(.footnote, design: .rounded).weight(.semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .shadow(color: .black.opacity(0.5), radius: 6, y: 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button {
                app.showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
            }
            .buttonStyle(IconButtonStyle(onImage: true))
            .accessibilityLabel(app.t(.settings))
            .accessibilityIdentifier("settingsGear")
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .frame(maxWidth: 660)
    }

    private func terrainCarousel(width: CGFloat) -> some View {
        let cardW = min(280, width * 0.68)
        let still = reduceMotion
        return ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 14) {
                ForEach(TerrainKind.allCases) { kind in
                    terrainCard(kind, width: cardW)
                        .id(kind)
                        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(still ? 1 : 1 - abs(phase.value) * 0.08)
                                .opacity(1 - abs(phase.value) * 0.35)
                                .rotation3DEffect(.degrees(still ? 0 : phase.value * -8), axis: (0, 1, 0))
                        }
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, (width - cardW) / 2)
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $carousel)
        .frame(height: cardW * 0.62 + 52)
        .onChange(of: carousel) { _, new in
            guard let new, new != app.progress.terrain else { return }
            Haptics.shared.play(.selection)
            SoundEngine.shared.play(.tick)
            withAnimation(.easeInOut(duration: 0.5)) { app.setTerrain(new) }
            SoundEngine.shared.setAmbience(new)
        }
    }

    private func terrainCard(_ kind: TerrainKind, width: CGFloat) -> some View {
        let selected = kind == app.progress.terrain
        return VStack(alignment: .leading, spacing: 6) {
            GeometryReader { g in
                let mid = g.frame(in: .global).midX
                let screen = g.size.width
                TerrainPostcard(kind: kind, parallax: reduceMotion ? 0 : (mid - screen) * -0.05)
            }
            .frame(width: width, height: width * 0.5)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(selected ? Palette.orange : Color.white.opacity(0.15), lineWidth: selected ? 2.5 : 1)
            )
            .shadow(color: selected ? Palette.orange.opacity(0.35) : .black.opacity(0.2), radius: 12, y: 6)
            HStack {
                Text(app.t(kind.nameKey))
                    .font(.system(.subheadline, design: .rounded).weight(.heavy))
                    .foregroundStyle(Palette.text)
                Spacer()
                Text(app.t(kind.timeKey))
                    .font(Typo.caption)
                    .foregroundStyle(Palette.accentText)
            }
            Text(app.t(kind.noteKey))
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(width: width)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(Motion.surface) { carousel = kind }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("terrain.\(kind.rawValue)")
    }

    private var continueCard: some View {
        Button {
            app.resume()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Palette.orange.opacity(0.18)).frame(width: 44, height: 44)
                    Image(systemName: "arrow.uturn.forward")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Palette.accentText)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.t(.continueMatch))
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundStyle(Palette.text)
                    if let s = app.savedMatch {
                        Text(continueDetail(s))
                            .font(.system(.caption, design: .rounded).weight(.semibold))
                            .foregroundStyle(Palette.secondaryText)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(Palette.faintText)
            }
            .card(padding: 14, radius: 20)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("continueMatch")
    }

    /// What the saved game is: the score of a match, or where a lesson, workshop or daily play stands.
    private func continueDetail(_ s: MatchSnapshot) -> String {
        let next = (s.training?.throwIndex ?? 0) + 1
        switch s.config.mode {
        case let .lesson(l):
            return "\(app.t(.academy)) · \(app.t(l.style.nameKey)) · \(app.t(.throwOf, next, Lesson.attempts))"
        case let .training(w):
            return "\(app.t(.training)) · \(app.t(w.nameKey)) · \(app.t(.throwOf, next, w.throwsPerRound))"
        case .daily:
            return "\(app.t(.daily)) · \(app.t(s.config.terrain.nameKey))"
        default:
            return "\(app.t(s.config.terrain.nameKey)) · \(s.rules.score[0]) – \(s.rules.score[1])"
        }
    }

    private var modes: some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return VStack(spacing: 12) {
            LazyVGrid(columns: columns, spacing: 12) {
                ModeCard(title: app.t(.match), note: app.t(.matchNote), id: "mode.match") {
                    HStack(spacing: -6) {
                        BouleIcon(set: app.progress.selected, size: 30)
                        JackIcon(size: 12).offset(y: 8)
                        BouleIcon(set: app.progress.selected.rivalSet, size: 30)
                    }
                } action: { app.path.append(.setup(twoPlayers: false)) }
                .cascade(4, shown: shown)
                ModeCard(title: app.t(.twoPlayers), note: app.t(.twoPlayersNote), id: "mode.two") {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Palette.accentText)
                } action: { app.path.append(.setup(twoPlayers: true)) }
                .cascade(5, shown: shown)
                ModeCard(title: app.t(.training), note: app.t(.trainingNote), id: "mode.training") {
                    ZStack {
                        ForEach(0..<3, id: \.self) { i in
                            Circle().strokeBorder(Palette.orange.opacity(1 - Double(i) * 0.3), lineWidth: 2)
                                .frame(width: CGFloat(14 + i * 12), height: CGFloat(14 + i * 12))
                        }
                        JackIcon(size: 8)
                    }
                } action: { app.path.append(.training) }
                .cascade(6, shown: shown)
                ModeCard(title: app.t(.daily), note: app.dailyDoneToday ? app.t(.dailyDoneToday) : app.t(.dailyNote), id: "mode.daily",
                         badge: app.progress.records.currentDayStreak(today: app.today) > 0
                            ? "🔥 \(app.progress.records.currentDayStreak(today: app.today))" : nil) {
                    DayBadge(day: app.today, done: app.dailyDoneToday)
                } action: { app.path.append(.daily) }
                .cascade(7, shown: shown)
            }
            ModeCard(title: app.t(.academy), note: app.t(.academyNote), id: "mode.academy", wide: true,
                     badge: app.progress.academyStars > 0 ? "★ \(app.progress.academyStars) / \(Lesson.allCases.count * 3)" : nil) {
                Image(systemName: "graduationcap.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Palette.accentText)
            } action: { app.path.append(.academy) }
            .cascade(8, shown: shown)
            ModeCard(title: app.t(.tournament), note: app.t(.tournamentNote), id: "mode.tournament", wide: true,
                     badge: app.progress.tournamentRound.map { app.t(.roundOf, $0 + 1, Tournament.rounds.count) }) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Palette.amber, Palette.orangeDeep], startPoint: .top, endPoint: .bottom))
            } action: { app.path.append(.tournament) }
            .cascade(9, shown: shown)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            footerButton(app.t(.collection), icon: "circle.grid.3x3.fill", id: "nav.collection") { app.path.append(.collection) }
            footerButton(app.t(.records), icon: "chart.bar.fill", id: "nav.records") { app.path.append(.records) }
            footerButton(app.t(.rules), icon: "book.fill", id: "nav.rules") { app.path.append(.rules) }
        }
    }

    private func footerButton(_ title: String, icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Palette.accentText)
                Text(title)
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .card(padding: 8, radius: 18)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier(id)
    }
}

/// A mode on the home screen, with its own little picture.
struct ModeCard<Art: View>: View {
    let title: String
    let note: String
    let id: String
    var wide = false
    var badge: String?
    @ViewBuilder let art: () -> Art
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: wide ? .center : .top, spacing: 12) {
                if wide { artBox }
                VStack(alignment: .leading, spacing: 6) {
                    if !wide {
                        HStack(alignment: .top) {
                            artBox
                            Spacer()
                            badgeView
                        }
                    }
                    Text(title)
                        .font(.system(.headline, design: .rounded).weight(.heavy))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(note)
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                if wide {
                    Spacer()
                    badgeView
                    Image(systemName: "chevron.right").foregroundStyle(Palette.faintText)
                }
            }
            .frame(maxWidth: .infinity, minHeight: wide ? 64 : 118, alignment: .topLeading)
            .card(padding: 14, radius: 22)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier(id)
        .accessibilityLabel("\(title). \(note)")
    }

    private var artBox: some View {
        art()
            .frame(width: 52, height: 40)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.orange.opacity(0.1)))
    }

    @ViewBuilder
    private var badgeView: some View {
        if let badge {
            Text(badge)
                .font(Typo.caption)
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Capsule().fill(Palette.amber))
        }
    }
}

/// Today's date as a little calendar leaf.
struct DayBadge: View {
    let day: String
    let done: Bool

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Palette.orange).frame(height: 8)
            Text(String(day.suffix(2)))
                .font(Typo.number(17))
                .foregroundStyle(Palette.text)
                .frame(maxHeight: .infinity)
        }
        .frame(width: 32, height: 34)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            if done {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.ok)
                    .background(Circle().fill(Palette.surface))
                    .offset(x: 5, y: 5)
            }
        }
    }
}

/// The terrain drawn live, as the background of the home screen.
struct LiveTerrainView: View {
    let terrain: TerrainKind
    let set: BouleSet
    var animate = true
    @State private var scene: GameScene?
    @State private var driver: ShowcaseDriver?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(hex: TerrainLook.of(terrain).skyHorizon)
                if let scene {
                    SpriteView(scene: scene, preferredFramesPerSecond: 60, options: [.ignoresSiblingOrder])
                        .accessibilityLabel(L10n.text(.axTerrain, .en))
                        .accessibilityHidden(true)
                }
            }
            .onAppear {
                guard scene == nil else { return }
                let d = ShowcaseDriver(terrain: terrain, set: set)
                let s = GameScene(terrain: terrain, field: d.world.field, size: geo.size)
                s.source = d
                s.reduceMotion = reduceMotion
                driver = d
                scene = s
            }
            .onChange(of: animate) { _, on in
                driver?.animate = on
                scene?.isPaused = !on
            }
            .onChange(of: set) { _, new in driver?.playerSet = new }
        }
    }
}
