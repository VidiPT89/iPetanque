import SwiftUI

@main
struct iPetanqueApp: App {
    @State private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var model = app
        let scheme = app.settings.appearance.colorScheme
        ZStack {
            NavigationStack(path: $model.path) {
                HomeView()
                    .navigationDestination(for: Route.self) { route in
                        switch route {
                        case let .setup(two): PlaySetupView(twoPlayers: two)
                        case .training: TrainingView()
                        case .academy: AcademyView()
                        case let .lesson(l): LessonView(lesson: l)
                        case .daily: DailyView()
                        case .tournament: TournamentView()
                        case .collection: CollectionView()
                        case .records: RecordsView()
                        case .rules: RulesView()
                        }
                    }
            }
            if !app.introFinished {
                IntroView {
                    withAnimation(.easeOut(duration: 0.3)) { app.introFinished = true }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .tint(Palette.orange)
        .preferredColorScheme(scheme)
        .animation(.easeInOut(duration: 0.35), value: app.settings.appearance)
        .sheet(isPresented: $model.showSettings) {
            SettingsView()
                .environment(app)
                .preferredColorScheme(scheme)
        }
        .fullScreenCover(isPresented: Binding(get: { app.activeMatch != nil }, set: { if !$0 { app.activeMatch = nil } })) {
            MatchCover(app: app)
                .environment(app)
                .preferredColorScheme(scheme)
        }
        .overlay(alignment: .top) {
            if app.saveFailedNotice {
                Text(app.t(.saveFailed))
                    .font(Typo.label)
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Capsule().fill(Palette.amber))
                    .padding(.top, 8)
                    .task {
                        try? await Task.sleep(for: .seconds(3))
                        app.saveFailedNotice = false
                    }
            }
        }
    }
}

/// The game on screen. The cover stays up when a new game replaces the current one ("Play again", "Restart",
/// next round): presenting by item would close and reopen it, which stops the new game as it starts.
private struct MatchCover: View {
    let app: AppModel
    /// Kept while the cover slides away, when there is no active match any more.
    @State private var config: MatchConfig?

    init(app: AppModel) {
        self.app = app
        _config = State(initialValue: app.activeMatch)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let config {
                // A new identity for each game, so it gets its own controller and scene.
                MatchView(config: config, app: app)
                    .id(config.id)
            }
        }
        .onChange(of: app.activeMatch, initial: true) { _, new in
            if let new { config = new }
        }
    }
}
