import SwiftUI

struct CollectionView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private func requirementText(_ r: BouleSet.Requirement) -> String {
        switch r {
        case .none: return app.t(.reqNone)
        case let .wins(n): return n == 1 ? app.t(.reqWin) : app.t(.reqWins, n)
        case let .carreaux(n): return n == 1 ? app.t(.reqCarreau) : app.t(.reqCarreaux, n)
        case let .trainingStars(n): return app.t(.reqTrainingStars, n)
        case let .dayStreak(n): return app.t(.reqDayStreak, n)
        case .championWins: return app.t(.reqChampion)
        case .cups: return app.t(.reqCup)
        case .fannies: return app.t(.reqFanny)
        }
    }

    var body: some View {
        let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]
        ScrollView {
            VStack(spacing: 16) {
                // The set in use, turning slowly.
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { tl in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    let frame = Int(t * 6) % BouleArt.rollFrames
                    VStack(spacing: 10) {
                        BouleIcon(set: app.progress.selected, size: 120, frame: frame)
                            .shadow(color: Palette.orange.opacity(0.3), radius: 24)
                        Text(app.t(app.progress.selected.nameKey))
                            .font(Typo.title(24))
                            .foregroundStyle(Palette.text)
                        Text("\(app.progress.unlocked.count) / \(BouleSet.allCases.count)")
                            .font(Typo.label)
                            .foregroundStyle(Palette.accentText)
                    }
                }
                .padding(.vertical, 8)
                .cascade(0, shown: shown)

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Array(BouleSet.allCases.enumerated()), id: \.element) { i, set in
                        let open = app.progress.unlocked.contains(set)
                        let inUse = app.progress.selected == set
                        Button {
                            guard open else {
                                Haptics.shared.play(.warning)
                                return
                            }
                            withAnimation(Motion.pop) { app.select(set) }
                            SoundEngine.shared.play(.steel(strength: 0.6))
                            Haptics.shared.play(.medium)
                        } label: {
                            VStack(spacing: 8) {
                                ZStack {
                                    BouleIcon(set: set, size: 64)
                                        .saturation(open ? 1 : 0)
                                        .opacity(open ? 1 : 0.35)
                                    if !open {
                                        Image(systemName: "lock.fill")
                                            .font(.system(size: 20, weight: .bold))
                                            .foregroundStyle(Palette.secondaryText)
                                    }
                                }
                                .scaleEffect(inUse ? 1.06 : 1)
                                Text(app.t(set.nameKey))
                                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                                    .foregroundStyle(Palette.text)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                Text(open ? (inUse ? app.t(.inUse) : app.t(.tapToUse)) : requirementText(set.requirement))
                                    .font(.system(.caption2, design: .rounded).weight(.semibold))
                                    .foregroundStyle(inUse ? Palette.accentText : Palette.secondaryText)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                    .frame(minHeight: 28, alignment: .top)
                            }
                            .frame(maxWidth: .infinity)
                            .card(padding: 12, radius: 20)
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(inUse ? Palette.orange : .clear, lineWidth: 2))
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("\(app.t(set.nameKey)). \(open ? (inUse ? app.t(.inUse) : app.t(.tapToUse)) : app.t(.locked) + ". " + requirementText(set.requirement))")
                        .accessibilityIdentifier("set.\(set.rawValue)")
                        .cascade(min(i + 1, 8), shown: shown)
                    }
                }
                Text(app.t(.cosmeticNote))
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(Palette.secondaryText)
                    .multilineTextAlignment(.center)
            }
            .padding(20)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(ChromeBackground())
        .navigationTitle(app.t(.collection))
        .onAppear { shown = true }
    }
}

struct RecordsView: View {
    @Environment(AppModel.self) private var app
    @State private var shown = false

    var body: some View {
        let r = app.progress.records
        let rows: [(String, String, Int)] = [
            ("flag.checkered", app.t(.recMatches), r.matches),
            ("trophy.fill", app.t(.recWins), r.wins),
            ("xmark.circle", app.t(.recLosses), max(0, r.matches - r.wins)),
            ("hand.raised.fill", app.t(.recEndsWon), r.endsWon),
            ("arrow.up.right", app.t(.recBiggestEnd), r.biggestEnd),
            ("sparkle", app.t(.recCarreaux), r.carreaux),
            ("calendar", app.t(.recDailyWins), r.dailyWins),
            ("flame.fill", app.t(.recBestStreak), r.bestDayStreak),
            ("rosette", app.t(.recCups), r.cups),
            ("graduationcap.fill", app.t(.recAcademy), app.progress.academyStars),
        ]
        ScrollView {
            VStack(spacing: 14) {
                if r.matches == 0 && r.dailyWins == 0 {
                    VStack(spacing: 10) {
                        HStack(spacing: -10) {
                            BouleIcon(set: app.progress.selected, size: 44)
                            JackIcon(size: 16).offset(y: 12)
                        }
                        Text(app.t(.emptyRecords))
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundStyle(Palette.secondaryText)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 24)
                    .cascade(0, shown: shown)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: row.0)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(Palette.accentText)
                            Text("\(row.2)")
                                .font(Typo.number(34))
                                .foregroundStyle(Palette.text)
                                .contentTransition(.numericText())
                            Text(row.1)
                                .font(.system(.caption, design: .rounded).weight(.semibold))
                                .foregroundStyle(Palette.secondaryText)
                                .lineLimit(2, reservesSpace: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card(padding: 14, radius: 20)
                        .accessibilityElement(children: .combine)
                        .cascade(i + 1, shown: shown)
                    }
                }
                if r.fannies > 0 {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().fill(LinearGradient(colors: [Palette.amber, Palette.orangeDeep], startPoint: .top, endPoint: .bottom))
                                .frame(width: 58, height: 58)
                            Text("13·0").font(Typo.number(15)).foregroundStyle(Palette.ink)
                        }
                        .shadow(color: Palette.orange.opacity(0.45), radius: 12)
                        VStack(alignment: .leading) {
                            Text(app.t(.recFannies)).font(Typo.heading).foregroundStyle(Palette.text)
                            Text("× \(r.fannies)").font(Typo.number(20)).foregroundStyle(Palette.accentText)
                        }
                        Spacer()
                    }
                    .card()
                    .cascade(10, shown: shown)
                }
            }
            .padding(20)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(ChromeBackground())
        .navigationTitle(app.t(.records))
        .onAppear { shown = true }
    }
}

struct RulesView: View {
    @Environment(AppModel.self) private var app
    @State private var shown = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionTitle(text: app.t(.rulesTitle))
                    .cascade(0, shown: shown)
                rule(1, app.t(.rulesBody1)) { RuleArt.distance }
                rule(2, app.t(.rulesBody2)) { RuleArt.point }
                rule(3, app.t(.rulesBody3)) { RuleArt.scoring }
                rule(4, app.t(.rulesBody4)) { RuleArt.rope }
                rule(5, app.t(.rulesBody5)) { RuleArt.thirteen }
                SectionTitle(text: app.t(.throwsTitle))
                    .padding(.top, 8)
                    .cascade(6, shown: shown)
                VStack(alignment: .leading, spacing: 14) {
                    Text(app.t(.throwsBody))
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(Palette.text)
                        .lineSpacing(4)
                    NavigationLink(value: Route.academy) {
                        Label(app.t(.learnInAcademy), systemImage: "graduationcap.fill")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("rules.academy")
                }
                .card()
                .cascade(7, shown: shown)
                SectionTitle(text: app.t(.historyTitle))
                    .padding(.top, 8)
                    .cascade(8, shown: shown)
                VStack(alignment: .leading, spacing: 12) {
                    TerrainPostcard(kind: .square)
                        .frame(height: 130)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Text(app.t(.historyBody1))
                    Text(app.t(.historyBody2))
                    Text(app.t(.historyBody3))
                }
                .font(.system(.body, design: .rounded))
                .foregroundStyle(Palette.text)
                .lineSpacing(4)
                .card()
                .cascade(9, shown: shown)
            }
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(ChromeBackground())
        .navigationTitle(app.t(.rules))
        .onAppear { shown = true }
    }

    private func rule<Art: View>(_ i: Int, _ text: String, @ViewBuilder art: () -> Art) -> some View {
        HStack(alignment: .top, spacing: 14) {
            art()
                .frame(width: 76, height: 76)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0xB98F5E)))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(text)
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 12, radius: 20)
        .cascade(i, shown: shown)
    }
}

/// Small drawings for the rules.
enum RuleArt {
    static var distance: some View {
        ZStack {
            Circle().strokeBorder(.white, lineWidth: 2).frame(width: 18, height: 18).offset(y: 24)
            Path { p in
                p.move(to: CGPoint(x: 38, y: 58))
                p.addLine(to: CGPoint(x: 38, y: 20))
            }
            .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            .foregroundStyle(.white.opacity(0.8))
            Text("6–10 m").font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundStyle(.white).offset(x: 14, y: 2)
            JackIcon(size: 10).offset(y: -22)
        }
    }

    static var point: some View {
        ZStack {
            JackIcon(size: 10)
            BouleIcon(set: .single, size: 20).offset(x: -10, y: 12)
            Circle().strokeBorder(Palette.amber, lineWidth: 2).frame(width: 26, height: 26).offset(x: -10, y: 12)
            BouleIcon(set: .blued, size: 20).offset(x: 18, y: -16)
        }
    }

    static var scoring: some View {
        ZStack {
            JackIcon(size: 10)
            BouleIcon(set: .single, size: 18).offset(x: -12, y: 8)
            BouleIcon(set: .single, size: 18).offset(x: 12, y: 10)
            BouleIcon(set: .blued, size: 18).offset(x: 2, y: -24)
            Text("+2").font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(Palette.amber).offset(x: 22, y: -18)
        }
    }

    static var rope: some View {
        ZStack {
            Rectangle().fill(.white).frame(width: 2, height: 76).offset(x: 14)
            BouleIcon(set: .single, size: 18).offset(x: 28, y: 4).opacity(0.5)
            Image(systemName: "xmark").font(.system(size: 12, weight: .black)).foregroundStyle(Palette.danger).offset(x: 28, y: -14)
            JackIcon(size: 10).offset(x: -14)
        }
    }

    static var thirteen: some View {
        Text("13").font(Typo.title(34)).foregroundStyle(.white).shadow(radius: 4)
    }
}
