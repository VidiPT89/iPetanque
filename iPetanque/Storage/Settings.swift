import Foundation

enum Language: String, Codable, CaseIterable, Sendable {
    case pt, en, fr, es

    /// First launch follows the system: its language if the app has it, English otherwise.
    static func initial(preferred: [String] = Locale.preferredLanguages) -> Language {
        guard let first = preferred.first?.lowercased() else { return .en }
        return Language(rawValue: String(first.prefix { $0 != "-" && $0 != "_" })) ?? .en
    }

    /// Between a label and its value; French puts a space before it.
    var colon: String { self == .fr ? "\u{00A0}: " : ": " }

    /// For numbers and dates, so they match the texts.
    var locale: Locale {
        switch self {
        case .pt: return Locale(identifier: "pt_PT")
        case .en: return Locale(identifier: "en_GB")
        case .fr: return Locale(identifier: "fr_FR")
        case .es: return Locale(identifier: "es_ES")
        }
    }
}

enum Appearance: String, Codable, CaseIterable, Sendable {
    case dark, light, system
}

enum AimLine: String, Codable, CaseIterable, Sendable {
    case on, short, off
}

enum PauseHand: String, Codable, CaseIterable, Sendable {
    case right, left
}

/// Everything in Settings. Stored on the device and applied at once.
struct SettingsData: Codable, Equatable, Sendable {
    var language: Language
    var appearance: Appearance = .system
    var effects = true
    var ambience = true
    var haptics = true
    /// Points to win a match: 13, or 7 for a quick game.
    var target = 13
    /// How far a pull goes: 0.75 (long pulls) to 1.25 (short pulls).
    var sensitivity = 1.0
    var aimLine: AimLine = .on
    var pauseHand: PauseHand = .right
    /// Slow-motion replays of a carreau and of the boule that wins a match.
    var replays = true

    init(language: Language) {
        self.language = language
    }

    enum CodingKeys: String, CodingKey {
        case language, appearance, effects, ambience, haptics, target, sensitivity, aimLine, pauseHand, replays
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        language = (try? c.decodeIfPresent(Language.self, forKey: .language)) ?? .initial()
        appearance = (try? c.decodeIfPresent(Appearance.self, forKey: .appearance)) ?? .system
        effects = (try? c.decodeIfPresent(Bool.self, forKey: .effects)) ?? true
        ambience = (try? c.decodeIfPresent(Bool.self, forKey: .ambience)) ?? true
        haptics = (try? c.decodeIfPresent(Bool.self, forKey: .haptics)) ?? true
        let t = (try? c.decodeIfPresent(Int.self, forKey: .target)) ?? 13
        target = t == 7 ? 7 : 13
        sensitivity = clamp((try? c.decodeIfPresent(Double.self, forKey: .sensitivity)) ?? 1, 0.75, 1.25)
        aimLine = (try? c.decodeIfPresent(AimLine.self, forKey: .aimLine)) ?? .on
        pauseHand = (try? c.decodeIfPresent(PauseHand.self, forKey: .pauseHand)) ?? .right
        replays = (try? c.decodeIfPresent(Bool.self, forKey: .replays)) ?? true
    }
}
