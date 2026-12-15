import SwiftUI

struct TrainingView: View {
    @Environment(AppModel.self) private var app
    @State private var shown = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ForEach(Array(Workshop.allCases.enumerated()), id: \.element) { i, w in
                    let best = app.progress.training[w.rawValue] ?? 0
                    Button {
                        app.startTraining(w)
                    } label: {
                        HStack(spacing: 14) {
                            WorkshopArt(workshop: w)
                                .frame(width: 84, height: 84)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(app.t(w.nameKey)).font(Typo.heading).foregroundStyle(Palette.text)
                                Text(app.t(w.noteKey))
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundStyle(Palette.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack {
                                    StarsView(count: w.stars(for: best), size: 14)
                                    Spacer()
                                    Text(app.t(.best, best))
                                        .font(Typo.caption)
                                        .foregroundStyle(Palette.accentText)
                                }
                            }
                            Image(systemName: "chevron.right").foregroundStyle(Palette.faintText)
                        }
                        .card(padding: 14, radius: 22)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("workshop.\(w.rawValue)")
                    .cascade(i, shown: shown)
                }
                Text("\(app.t(.stars))\(app.lang.colon)\(app.progress.trainingStars) / 9")
                    .font(Typo.label)
                    .foregroundStyle(Palette.secondaryText)
                    .padding(.top, 6)
            }
            .padding(20)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(ChromeBackground())
        .navigationTitle(app.t(.training))
        .onAppear { shown = true }
    }
}

/// A picture for each workshop.
struct WorkshopArt: View {
    let workshop: Workshop

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: TerrainLook.of(workshop.terrain).groundLight),
                                              Color(hex: TerrainLook.of(workshop.terrain).ground)], startPoint: .top, endPoint: .bottom))
            switch workshop {
            case .pointing:
                ForEach(0..<3, id: \.self) { i in
                    Ellipse().strokeBorder(Color.white.opacity(0.9 - Double(i) * 0.25), lineWidth: 2)
                        .frame(width: CGFloat(24 + i * 18), height: CGFloat(12 + i * 9))
                }
                JackIcon(size: 10)
                BouleIcon(set: .single, size: 20).offset(x: -14, y: 10)
            case .shooting:
                BouleIcon(set: .blued, size: 26)
                Circle().strokeBorder(Palette.danger, lineWidth: 2.5).frame(width: 36, height: 36)
                Image(systemName: "arrow.up").font(.system(size: 16, weight: .black)).foregroundStyle(.white).offset(y: 30)
            case .carreau:
                BouleIcon(set: .single, size: 26).offset(x: -4)
                BouleIcon(set: .blued, size: 22).offset(x: 22, y: -14).opacity(0.7)
                Image(systemName: "sparkle").font(.system(size: 18, weight: .bold)).foregroundStyle(Palette.amber).offset(x: 10, y: -12)
            }
        }
        .accessibilityHidden(true)
    }
}

struct DailyView: View {
    @Environment(AppModel.self) private var app
    @State private var shown = false

    var body: some View {
        let play = app.daily
        ScrollView {
            VStack(spacing: 18) {
                ZStack(alignment: .bottomLeading) {
                    TerrainPostcard(kind: play.terrain)
                        .frame(height: 190)
                    LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.dayText(play.day))
                            .font(Typo.caption)
                            .foregroundStyle(.white.opacity(0.8))
                        Text(app.t(play.terrain.nameKey))
                            .font(Typo.title(24))
                            .foregroundStyle(.white)
                    }
                    .padding(16)
                }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: .black.opacity(0.2), radius: 14, y: 8)
                .cascade(0, shown: shown)

                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(text: app.t(.dailyObjective))
                    HStack(spacing: 12) {
                        Image(systemName: play.objective == .scoreTwo ? "2.circle.fill" : "scope")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(Palette.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.t(play.objective == .scoreTwo ? .scoreTwo : .takePoint))
                                .font(Typo.heading)
                                .foregroundStyle(Palette.text)
                            Text(app.t(play.inHand == 2 ? .inHandTwo : .inHandOne))
                                .font(.system(.subheadline, design: .rounded))
                                .foregroundStyle(Palette.secondaryText)
                        }
                        Spacer()
                        HStack(spacing: -6) {
                            ForEach(0..<play.inHand, id: \.self) { _ in BouleIcon(set: app.progress.selected, size: 30) }
                        }
                    }
                    DailyDiagram(play: play, set: app.progress.selected)
                        .frame(height: 150)
                }
                .card()
                .cascade(1, shown: shown)

                HStack {
                    Label(app.t(.streak, app.progress.records.currentDayStreak(today: app.today)), systemImage: "flame.fill")
                        .font(Typo.label)
                        .foregroundStyle(Palette.accentText)
                    Spacer()
                    if app.dailyDoneToday {
                        Label(app.t(.dailyDoneToday), systemImage: "checkmark.seal.fill")
                            .font(Typo.label)
                            .foregroundStyle(Palette.ok)
                    }
                }
                .padding(.horizontal, 4)
                .cascade(2, shown: shown)

                Button {
                    app.startDaily()
                } label: {
                    Text(app.dailyDoneToday ? app.t(.tryAgain) : app.t(.start))
                }
                .buttonStyle(PrimaryButtonStyle(tall: true))
                .accessibilityIdentifier("startDaily")
                .cascade(3, shown: shown)
                if app.dailyDoneToday && app.progress.records.dailySolvedIn != nil {
                    DailyShareButton(play: play, identifier: "shareDaily.today")
                        .cascade(4, shown: shown)
                }
            }
            .padding(20)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(ChromeBackground())
        .navigationTitle(app.t(.daily))
        .onAppear { shown = true }
    }
}

/// The day's situation seen from above.
struct DailyDiagram: View {
    let play: DailyPlay
    let set: BouleSet

    var body: some View {
        GeometryReader { geo in
            let all = [play.jack] + play.rivalBoules + play.ownBoules
            let minX = all.map(\.x).min()! - 0.4, maxX = all.map(\.x).max()! + 0.4
            let minY = all.map(\.y).min()! - 0.3, maxY = all.map(\.y).max()! + 0.3
            let scale = min(geo.size.width / (maxX - minX), geo.size.height / (maxY - minY))
            let cx = (minX + maxX) / 2, cy = (minY + maxY) / 2
            let size = geo.size
            let pt: (Vec2) -> CGPoint = { p in
                CGPoint(x: size.width / 2 + (p.x - cx) * scale, y: size.height / 2 - (p.y - cy) * scale)
            }
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(hex: TerrainLook.of(play.terrain).ground))
                ForEach(1..<4, id: \.self) { i in
                    Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                        .frame(width: Double(i) * 0.3 * scale * 2, height: Double(i) * 0.3 * scale * 2)
                        .position(pt(play.jack))
                }
                ForEach(Array(play.rivalBoules.enumerated()), id: \.offset) { _, p in
                    BouleIcon(set: set.rivalSet, size: max(14, 0.075 * scale)).position(pt(p))
                }
                ForEach(Array(play.ownBoules.enumerated()), id: \.offset) { _, p in
                    BouleIcon(set: set, size: max(14, 0.075 * scale)).position(pt(p))
                }
                JackIcon(size: max(7, 0.03 * scale)).position(pt(play.jack))
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .accessibilityHidden(true)
    }
}

struct TournamentView: View {
    @Environment(AppModel.self) private var app
    @State private var shown = false

    private func roundName(_ i: Int) -> String {
        app.t([L10n.Key.roundGroup, .roundQuarter, .roundSemi, .roundFinal][i])
    }

    var body: some View {
        let current = app.progress.tournamentRound
        ScrollView {
            VStack(spacing: 16) {
                HStack(spacing: 14) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(LinearGradient(colors: [Palette.amber, Palette.orangeDeep], startPoint: .top, endPoint: .bottom))
                        .shadow(color: Palette.orange.opacity(0.5), radius: 12)
                    Text(app.t(.tournamentIntro))
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .card()
                .cascade(0, shown: shown)

                ForEach(Tournament.rounds, id: \.index) { r in
                    let done = (current ?? 0) > r.index
                    let now = (current ?? 0) == r.index
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().fill(done ? Palette.ok : now ? Palette.orange : Palette.chrome2).frame(width: 30, height: 30)
                            if done {
                                Image(systemName: "checkmark").font(.system(size: 13, weight: .black)).foregroundStyle(.white)
                            } else {
                                Text("\(r.index + 1)").font(Typo.number(14)).foregroundStyle(now ? Palette.ink : Palette.secondaryText)
                            }
                        }
                        PortraitView(persona: r.rival, size: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(roundName(r.index)).font(.system(.headline, design: .rounded).weight(.heavy)).foregroundStyle(Palette.text)
                            Text("\(r.rival.name) · \(app.t(r.rival.level.nameKey))")
                                .font(.system(.caption, design: .rounded)).foregroundStyle(Palette.secondaryText)
                            Text(app.t(r.terrain.nameKey))
                                .font(Typo.caption).foregroundStyle(Palette.accentText)
                        }
                        Spacer()
                    }
                    .card(padding: 12, radius: 20)
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(now ? Palette.orange : .clear, lineWidth: 2))
                    .opacity(done || now ? 1 : 0.7)
                    .cascade(r.index + 1, shown: shown)
                }

                Button {
                    app.startTournamentRound()
                } label: {
                    Text(current == nil ? app.t(.startTournament) : app.t(.playRound))
                }
                .buttonStyle(PrimaryButtonStyle(tall: true))
                .accessibilityIdentifier("startTournament")
                .cascade(6, shown: shown)
                if app.progress.records.cups > 0 {
                    Label("\(app.t(.recCups))\(app.lang.colon)\(app.progress.records.cups)", systemImage: "trophy")
                        .font(Typo.label)
                        .foregroundStyle(Palette.accentText)
                }
            }
            .padding(20)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(ChromeBackground())
        .navigationTitle(app.t(.tournament))
        .onAppear { shown = true }
    }
}
