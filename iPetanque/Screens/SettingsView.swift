import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false

    var body: some View {
        @Bindable var model = app
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    section(app.t(.language)) {
                        VStack(spacing: 6) {
                            OrangeSegmented(options: [(Language.pt, app.t(.portuguese)), (.en, app.t(.english))],
                                            selection: $model.settings.language, identifier: "language")
                            OrangeSegmented(options: [(Language.fr, app.t(.french)), (.es, app.t(.spanish))],
                                            selection: $model.settings.language, identifier: "language")
                        }
                            .accessibilityElement(children: .contain)
                            .accessibilityLabel(app.t(.language))
                    }
                    section(app.t(.appearance)) {
                        OrangeSegmented(options: [(Appearance.dark, app.t(.dark)), (.light, app.t(.light)), (.system, app.t(.system))],
                                        selection: $model.settings.appearance, identifier: "appearance")
                            .accessibilityElement(children: .contain)
                            .accessibilityLabel(app.t(.appearance))
                    }
                    section(app.t(.sound)) {
                        group {
                            toggleRow(app.t(.effects), icon: "speaker.wave.2.fill", isOn: $model.settings.effects, id: "effects")
                            divider
                            toggleRow(app.t(.ambience), icon: "leaf.fill", isOn: $model.settings.ambience, id: "ambience")
                            divider
                            toggleRow(app.t(.haptics), icon: "iphone.radiowaves.left.and.right", isOn: $model.settings.haptics, id: "haptics")
                        }
                    }
                    section(app.t(.game)) {
                        group {
                            labeled(app.t(.matchTo), icon: "flag.checkered") {
                                OrangeSegmented(options: [(13, app.t(.points13)), (7, app.t(.points7))], selection: $model.settings.target, identifier: "target")
                                    .frame(maxWidth: 240)
                            }
                            divider
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Label(app.t(.sensitivity), systemImage: "hand.draw.fill").foregroundStyle(Palette.text)
                                    Spacer()
                                    Text(String(format: "×%.2f", locale: app.lang.locale, app.settings.sensitivity))
                                        .font(Typo.number(15))
                                        .foregroundStyle(Palette.accentText)
                                }
                                Slider(value: $model.settings.sensitivity, in: 0.75...1.25, step: 0.05)
                                    .tint(Palette.orange)
                                    .accessibilityLabel(app.t(.sensitivity))
                            }
                            .padding(.vertical, 12)
                            divider
                            labeled(app.t(.aimLine), icon: "scope") {
                                OrangeSegmented(options: [(AimLine.on, app.t(.aimOn)), (.short, app.t(.aimShort)), (.off, app.t(.aimOff))],
                                                selection: $model.settings.aimLine, identifier: "aim")
                                    .frame(maxWidth: 280)
                            }
                            divider
                            labeled(app.t(.pauseButton), icon: "pause.circle.fill") {
                                OrangeSegmented(options: [(PauseHand.left, app.t(.left)), (.right, app.t(.right))],
                                                selection: $model.settings.pauseHand, identifier: "hand")
                                    .frame(maxWidth: 240)
                            }
                            divider
                            toggleRow(app.t(.replays), icon: "slowmo", isOn: $model.settings.replays, id: "replays")
                        }
                    }
                    section(app.t(.about)) {
                        VStack(spacing: 8) {
                            AppLogo(size: 104)
                                .padding(.bottom, 4)
                            Text(L10n.developedBy)
                                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                .foregroundStyle(Palette.text)
                            Link(L10n.website, destination: URL(string: L10n.website)!)
                                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                .foregroundStyle(Palette.accentText)
                                .accessibilityIdentifier("link.website")
                            Link(L10n.github, destination: URL(string: L10n.github)!)
                                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                .foregroundStyle(Palette.accentText)
                                .accessibilityIdentifier("link.github")
                            Text("\(app.t(.version)) \(app.appVersion)")
                                .font(Typo.caption)
                                .foregroundStyle(Palette.secondaryText)
                                .padding(.top, 2)
                            Divider().overlay(Palette.surfaceStroke).padding(.vertical, 6)
                            Label(app.t(.privacy), systemImage: "lock.shield.fill")
                                .font(Typo.label)
                                .foregroundStyle(Palette.text)
                            Text(app.t(.privacyText))
                                .font(.system(.footnote, design: .rounded))
                                .foregroundStyle(Palette.secondaryText)
                                .multilineTextAlignment(.center)
                            Link(app.t(.privacyPolicy), destination: URL(string: "https://github.com/VidiPT89/iPetanque/blob/main/PRIVACY.md")!)
                                .font(.system(.footnote, design: .rounded).weight(.semibold))
                                .foregroundStyle(Palette.accentText)
                                .accessibilityIdentifier("link.privacy")
                        }
                        .frame(maxWidth: .infinity)
                        .card()
                    }
                    Button(role: .destructive) {
                        confirmReset = true
                    } label: {
                        Label(app.t(.reset), systemImage: "trash")
                            .font(.system(.subheadline, design: .rounded).weight(.bold))
                            .foregroundStyle(Palette.danger)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("resetData")
                }
                .padding(20)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
            .background(ChromeBackground())
            .navigationTitle(app.t(.settings))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Palette.chrome, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(app.t(.close)) { dismiss() }
                        .font(.system(.body, design: .rounded).weight(.bold))
                        .foregroundStyle(Palette.accentText)
                        .accessibilityIdentifier("closeSettings")
                }
            }
            .confirmationDialog(app.t(.resetConfirm), isPresented: $confirmReset, titleVisibility: .visible) {
                Button(app.t(.resetDo), role: .destructive) {
                    app.resetAll()
                    Haptics.shared.play(.warning)
                }
                Button(app.t(.cancel), role: .cancel) {}
            }
        }
        .tint(Palette.orange)
    }

    private var divider: some View { Divider().overlay(Palette.surfaceStroke) }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: title)
            content()
        }
    }

    private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Palette.surface))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.surfaceStroke, lineWidth: 1))
    }

    private func toggleRow(_ title: String, icon: String, isOn: Binding<Bool>, id: String) -> some View {
        Toggle(isOn: isOn) {
            Label(title, systemImage: icon).foregroundStyle(Palette.text)
        }
        .tint(Palette.orange)
        .frame(minHeight: 52)
        .accessibilityIdentifier("toggle.\(id)")
    }

    private func labeled<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Label(title, systemImage: icon).foregroundStyle(Palette.text)
                Spacer()
                content()
            }
            VStack(alignment: .leading, spacing: 8) {
                Label(title, systemImage: icon).foregroundStyle(Palette.text)
                content()
            }
        }
        .padding(.vertical, 10)
    }
}
