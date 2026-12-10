import SwiftUI

/// Choose the format, the terrain and (against the rival) the level.
struct PlaySetupView: View {
    let twoPlayers: Bool
    @Environment(AppModel.self) private var app
    @State private var format: MatchFormat = .singles
    @State private var terrain: TerrainKind = .square
    @State private var level: RivalLevel = .beginner
    @State private var target = 13
    @State private var shown = false

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 10) {
                    SectionTitle(text: app.t(.format))
                    ForEach(MatchFormat.allCases) { f in
                        choiceRow(selected: format == f, id: "format.\(f.rawValue)") {
                            format = f
                        } content: {
                            HStack(spacing: 14) {
                                HStack(spacing: -8) {
                                    ForEach(0..<f.playersPerTeam, id: \.self) { _ in
                                        BouleIcon(set: app.progress.selected, size: 26)
                                    }
                                }
                                .frame(width: 70, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(app.t(f.nameKey)).font(Typo.heading).foregroundStyle(Palette.text)
                                    Text(app.t(f.noteKey)).font(.system(.caption, design: .rounded)).foregroundStyle(Palette.secondaryText)
                                }
                            }
                        }
                    }
                }
                .cascade(0, shown: shown)

                VStack(spacing: 10) {
                    SectionTitle(text: app.t(.terrain))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(TerrainKind.allCases) { k in
                                Button {
                                    withAnimation(Motion.button) { terrain = k }
                                    SoundEngine.shared.play(.tick)
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        TerrainPostcard(kind: k)
                                            .frame(width: 150, height: 86)
                                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .strokeBorder(terrain == k ? Palette.orange : Palette.surfaceStroke, lineWidth: terrain == k ? 2.5 : 1))
                                        Text(app.t(k.nameKey))
                                            .font(.system(.caption, design: .rounded).weight(.bold))
                                            .foregroundStyle(terrain == k ? Palette.accentText : Palette.text)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.7)
                                    }
                                    .frame(width: 150)
                                }
                                .buttonStyle(PressableStyle())
                                .accessibilityAddTraits(terrain == k ? .isSelected : [])
                                .accessibilityIdentifier("pick.\(k.rawValue)")
                            }
                        }
                        .padding(.horizontal, 2)
                        .padding(.vertical, 4)
                    }
                    Text(app.t(terrain.noteKey))
                        .font(.system(.footnote, design: .rounded))
                        .foregroundStyle(Palette.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 4)
                }
                .cascade(1, shown: shown)

                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: app.t(.length))
                    OrangeSegmented(options: [(13, app.t(.points13)), (7, app.t(.points7)), (1, app.t(.oneEnd))],
                                    selection: $target, identifier: "length")
                    Text(target == 1 ? app.t(.oneEndNote) : app.t(.pauseRulesMatch, target))
                        .font(.system(.footnote, design: .rounded))
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 4)
                }
                .cascade(2, shown: shown)

                if !twoPlayers {
                    VStack(spacing: 10) {
                        SectionTitle(text: app.t(.opponent))
                        ForEach(RivalLevel.allCases) { l in
                            choiceRow(selected: level == l, id: "level.\(l.rawValue)") {
                                level = l
                            } content: {
                                HStack(spacing: 14) {
                                    PortraitView(persona: .forLevel(l), size: 50)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(RivalPersona.forLevel(l).name).font(Typo.heading).foregroundStyle(Palette.text)
                                        Text("\(app.t(l.nameKey)) · \(app.t(l.noteKey))")
                                            .font(.system(.caption, design: .rounded))
                                            .foregroundStyle(Palette.secondaryText)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }
                    .cascade(3, shown: shown)
                }

                Button {
                    app.startMatch(format: format, terrain: terrain, level: twoPlayers ? nil : level, twoPlayers: twoPlayers, target: target)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "play.fill")
                        Text(app.t(.start))
                    }
                }
                .buttonStyle(PrimaryButtonStyle(tall: true))
                .accessibilityIdentifier("startMatch")
                .cascade(4, shown: shown)
            }
            .padding(20)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(ChromeBackground())
        .navigationTitle(app.t(twoPlayers ? .twoPlayers : .match))
        .navigationBarTitleDisplayMode(.large)
        .onAppear {
            format = app.progress.format
            terrain = app.progress.terrain
            level = app.progress.level
            target = app.settings.target
            shown = true
        }
    }

    private func choiceRow<Content: View>(selected: Bool, id: String, action: @escaping () -> Void,
                                          @ViewBuilder content: () -> Content) -> some View {
        Button {
            withAnimation(Motion.button) { action() }
            SoundEngine.shared.play(.tick)
        } label: {
            HStack {
                content()
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(selected ? Palette.orange : Palette.faintText)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Palette.surface)
                    .shadow(color: selected ? Palette.orange.opacity(0.25) : .black.opacity(0.1), radius: selected ? 14 : 8, y: 4)
            )
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(selected ? Palette.orange : Palette.surfaceStroke, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}
