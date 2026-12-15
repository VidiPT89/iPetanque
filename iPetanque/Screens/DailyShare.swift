import SwiftUI

extension AppModel {
    /// "15 December 2026", in the language of the app.
    func dayText(_ day: String) -> String {
        guard let date = DayKey.date(from: day) else { return day }
        return date.formatted(.dateTime.day().month(.wide).year().locale(lang.locale))
    }

    /// How the day went, in a line: solved, and in how many tries, or the tries so far.
    func dailyTriesText() -> String {
        guard let solved = progress.records.dailySolvedIn else { return t(.triesSoFar, progress.records.dailyTries) }
        return solved == 1 ? t(.solvedFirstTry) : t(.solvedInTries, solved)
    }

    /// The message that goes with the card.
    func dailyShareText(_ play: DailyPlay) -> String {
        var lines = ["iPetanque · \(t(.daily)), \(dayText(play.day))",
                     "\(progress.records.dailySolvedIn == nil ? "⚪️" : "🎯") \(dailyTriesText())"]
        let streak = progress.records.currentDayStreak(today: play.day)
        if streak > 1 { lines.append("🔥 \(t(.streak, streak))") }
        lines.append(t(.shareChallenge))
        lines.append(L10n.appStore)
        return lines.joined(separator: "\n")
    }
}

/// The picture that is shared: the situation of the day and how it went. Always dark, whatever the appearance.
struct DailyShareCard: View {
    let app: AppModel
    let play: DailyPlay

    var body: some View {
        let solved = app.progress.records.dailySolvedIn != nil
        let streak = app.progress.records.currentDayStreak(today: play.day)
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                TerrainPostcard(kind: play.terrain)
                LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: Color(hex: 0x14110F), location: 0.62)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.t(.daily)).font(.system(size: 26, weight: .heavy, design: .rounded))
                    Text("\(app.dayText(play.day)) · \(app.t(play.terrain.nameKey))")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .opacity(0.85)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(16)
            }
            .frame(width: 360, height: 150)
            .clipped()
            VStack(spacing: 14) {
                DailyDiagram(play: play, set: app.progress.selected)
                    .frame(height: 150)
                Text(app.t(play.objective == .scoreTwo ? .scoreTwo : .takePoint))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .opacity(0.75)
                Label(app.dailyTriesText(), systemImage: solved ? "checkmark.seal.fill" : "scope")
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0xF99C00))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if streak > 1 {
                    Label(app.t(.streak, streak), systemImage: "flame.fill")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                }
                HStack(spacing: 10) {
                    AppLogo(size: 38)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("iPetanque").font(.system(size: 16, weight: .heavy, design: .rounded))
                        Text("ividi.dev").font(.system(size: 12, weight: .medium, design: .rounded)).opacity(0.7)
                    }
                    Spacer()
                    Text(app.t(.shareChallenge))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.trailing)
                }
                .padding(.top, 2)
            }
            .padding(16)
        }
        .foregroundStyle(.white)
        .frame(width: 360)
        .background(Color(hex: 0x14110F))
        .environment(\.colorScheme, .dark)
    }
}

/// Shares the card and its message. The card is drawn once, on this device; nothing is sent by the app itself.
struct DailyShareButton: View {
    let play: DailyPlay
    /// The result and the screen of the day behind it can both show the button.
    var identifier = "shareDaily"
    @Environment(AppModel.self) private var app
    @State private var card: Image?

    var body: some View {
        // A container, not a Group: with nothing inside yet, a Group would never run the task that draws the card.
        ZStack {
            Color.clear.frame(height: 50)
            if let card {
                ShareLink(item: card, message: Text(app.dailyShareText(play)),
                          preview: SharePreview(app.t(.daily), image: card)) {
                    Label(app.t(.share), systemImage: "square.and.arrow.up")
                }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier(identifier)
            }
        }
        .task(id: "\(app.lang.rawValue) \(app.dailyTriesText())") {
            let renderer = ImageRenderer(content: DailyShareCard(app: app, play: play))
            renderer.scale = 3
            renderer.isOpaque = true
            card = renderer.uiImage.map { Image(uiImage: $0) }
        }
    }
}
