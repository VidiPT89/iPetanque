import Foundation

/// On-device storage in a UserDefaults suite. Nothing leaves the device.
final class Store {
    static let suiteName = "iPetanque"
    static let testingSuiteName = "iPetanque.uitesting"
    private static let progressKey = "progress.v1"
    private static let settingsKey = "settings.v1"
    private static let matchKey = "match.v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The app store. With `-uiTesting`, a separate suite, wiped on launch.
    static func make(uiTesting: Bool) -> Store {
        if uiTesting {
            let d = UserDefaults(suiteName: testingSuiteName) ?? .standard
            d.removePersistentDomain(forName: testingSuiteName)
            return Store(defaults: d)
        }
        return Store(defaults: UserDefaults(suiteName: suiteName) ?? .standard)
    }

    func loadProgress() -> PlayerProgress {
        guard let data = defaults.data(forKey: Store.progressKey),
              let p = try? JSONDecoder().decode(PlayerProgress.self, from: data) else { return PlayerProgress() }
        return p
    }

    func loadSettings(defaultLanguage: Language = .initial()) -> SettingsData {
        guard let data = defaults.data(forKey: Store.settingsKey),
              let s = try? JSONDecoder().decode(SettingsData.self, from: data) else {
            return SettingsData(language: defaultLanguage)
        }
        return s
    }

    @discardableResult
    func save(_ progress: PlayerProgress) -> Bool { write(progress, key: Store.progressKey) }

    @discardableResult
    func save(_ settings: SettingsData) -> Bool { write(settings, key: Store.settingsKey) }

    /// A match left half-way, to pick up again.
    func loadMatch<T: Decodable>(_ type: T.Type) -> T? {
        guard let data = defaults.data(forKey: Store.matchKey) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    @discardableResult
    func saveMatch<T: Encodable>(_ value: T?) -> Bool {
        guard let value else {
            defaults.removeObject(forKey: Store.matchKey)
            return true
        }
        return write(value, key: Store.matchKey)
    }

    /// Clears records, collection and any match in progress. Settings stay.
    func resetProgress() {
        defaults.removeObject(forKey: Store.progressKey)
        defaults.removeObject(forKey: Store.matchKey)
    }

    private func write<T: Encodable>(_ value: T, key: String) -> Bool {
        do {
            let data = try JSONEncoder().encode(value)
            defaults.set(data, forKey: key)
            return true
        } catch {
            return false
        }
    }
}
