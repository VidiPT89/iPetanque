import Foundation

/// The twelve sets of boules. All cosmetic: none changes the throw.
enum BouleSet: String, Codable, CaseIterable, Identifiable, Sendable {
    case smooth, single, double, blued, bronze, chrome, waves, stars, copper, titanium, oldGold, algarve

    var id: String { rawValue }

    /// What opens it.
    var requirement: Requirement {
        switch self {
        case .smooth, .single: return .none
        case .double: return .wins(1)
        case .blued: return .carreaux(1)
        case .bronze: return .wins(5)
        case .chrome: return .trainingStars(6)
        case .waves: return .dayStreak(3)
        case .stars: return .dayStreak(7)
        case .copper: return .championWins(1)
        case .titanium: return .carreaux(10)
        case .oldGold: return .cups(1)
        case .algarve: return .fannies(1)
        }
    }

    enum Requirement: Equatable, Sendable {
        case none
        case wins(Int)
        case carreaux(Int)
        case trainingStars(Int)
        case dayStreak(Int)
        case championWins(Int)
        case cups(Int)
        case fannies(Int)
    }
}

/// What one finished game tells the records and the collection.
struct MatchSummary: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case match(RivalLevel?)
        case tournament(round: Int)
    }

    var kind: Kind
    var won: Bool
    var endsWon: Int
    var biggestEnd: Int
    var carreaux: Int
    var fanny: Bool
}

struct Records: Codable, Equatable, Sendable {
    var matches = 0
    var wins = 0
    var endsWon = 0
    var biggestEnd = 0
    var carreaux = 0
    var championWins = 0
    var cups = 0
    var fannies = 0
    var dailyWins = 0
    var dayStreak = 0
    var bestDayStreak = 0
    var lastDailyWin: String?
    var lastDailyPlayed: String?
    /// Tries at the Play of the Day on `lastDailyPlayed`, up to the first success.
    var dailyTries = 0
    /// In how many tries that day was solved; nil while it is not.
    var dailySolvedIn: Int?

    init() {}

    enum CodingKeys: String, CodingKey {
        case matches, wins, endsWon, biggestEnd, carreaux, championWins, cups, fannies
        case dailyWins, dayStreak, bestDayStreak, lastDailyWin, lastDailyPlayed, dailyTries, dailySolvedIn
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func int(_ k: CodingKeys) -> Int { (try? c.decodeIfPresent(Int.self, forKey: k)) ?? 0 }
        matches = int(.matches)
        wins = int(.wins)
        endsWon = int(.endsWon)
        biggestEnd = int(.biggestEnd)
        carreaux = int(.carreaux)
        championWins = int(.championWins)
        cups = int(.cups)
        fannies = int(.fannies)
        dailyWins = int(.dailyWins)
        dayStreak = int(.dayStreak)
        bestDayStreak = int(.bestDayStreak)
        lastDailyWin = try? c.decodeIfPresent(String.self, forKey: .lastDailyWin)
        lastDailyPlayed = try? c.decodeIfPresent(String.self, forKey: .lastDailyPlayed)
        dailyTries = int(.dailyTries)
        dailySolvedIn = try? c.decodeIfPresent(Int.self, forKey: .dailySolvedIn)
    }

    /// The day streak as it stands today: a missed day resets it.
    func currentDayStreak(today: String) -> Int {
        guard let last = lastDailyWin, let gap = DayKey.daysBetween(last, today) else { return 0 }
        return gap <= 1 ? dayStreak : 0
    }
}

/// Everything the player has done, kept on the device.
struct PlayerProgress: Codable, Equatable, Sendable {
    var records = Records()
    var unlocked: [BouleSet] = [.smooth, .single]
    var selected: BouleSet = .single
    var terrain: TerrainKind = .square
    var format: MatchFormat = .singles
    var level: RivalLevel = .beginner
    /// The last rival played; nil before there was a choice, when the level decides.
    var rival: RivalPersona?
    /// Best points per workshop.
    var training: [String: Int] = [:]
    /// Best points per academy lesson.
    var lessons: [String: Int] = [:]
    /// The next tournament round to play, when a run is on.
    var tournamentRound: Int?
    /// The app version in which a review was last asked for.
    var reviewAskedIn: String?

    init() {}

    enum CodingKeys: String, CodingKey {
        case records, unlocked, selected, terrain, format, level, training, lessons, tournamentRound, rival, reviewAskedIn
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        records = (try? c.decodeIfPresent(Records.self, forKey: .records)) ?? Records()
        // Unknown set names from a newer version are skipped, not fatal.
        let names = (try? c.decodeIfPresent([String].self, forKey: .unlocked)) ?? []
        var sets = names.compactMap(BouleSet.init(rawValue:))
        for s in [BouleSet.smooth, .single] where !sets.contains(s) { sets.append(s) }
        unlocked = BouleSet.allCases.filter { sets.contains($0) }
        let sel = (try? c.decodeIfPresent(String.self, forKey: .selected)).flatMap { $0 }.flatMap(BouleSet.init(rawValue:))
        selected = sel.flatMap { unlocked.contains($0) ? $0 : nil } ?? .single
        terrain = (try? c.decodeIfPresent(String.self, forKey: .terrain)).flatMap { $0 }.flatMap(TerrainKind.init(rawValue:)) ?? .square
        format = (try? c.decodeIfPresent(String.self, forKey: .format)).flatMap { $0 }.flatMap(MatchFormat.init(rawValue:)) ?? .singles
        level = (try? c.decodeIfPresent(String.self, forKey: .level)).flatMap { $0 }.flatMap(RivalLevel.init(rawValue:)) ?? .beginner
        training = (try? c.decodeIfPresent([String: Int].self, forKey: .training)) ?? [:]
        lessons = (try? c.decodeIfPresent([String: Int].self, forKey: .lessons)) ?? [:]
        tournamentRound = (try? c.decodeIfPresent(Int.self, forKey: .tournamentRound)).flatMap { $0 }
        rival = (try? c.decodeIfPresent(String.self, forKey: .rival)).flatMap { $0 }.flatMap(RivalPersona.init(rawValue:))
        reviewAskedIn = (try? c.decodeIfPresent(String.self, forKey: .reviewAskedIn)).flatMap { $0 }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(records, forKey: .records)
        try c.encode(unlocked.map(\.rawValue), forKey: .unlocked)
        try c.encode(selected.rawValue, forKey: .selected)
        try c.encode(terrain.rawValue, forKey: .terrain)
        try c.encode(format.rawValue, forKey: .format)
        try c.encode(level.rawValue, forKey: .level)
        try c.encode(training, forKey: .training)
        try c.encode(lessons, forKey: .lessons)
        try c.encodeIfPresent(tournamentRound, forKey: .tournamentRound)
        try c.encodeIfPresent(rival?.rawValue, forKey: .rival)
        try c.encodeIfPresent(reviewAskedIn, forKey: .reviewAskedIn)
    }

    var trainingStars: Int {
        Workshop.allCases.reduce(0) { $0 + $1.stars(for: training[$1.rawValue] ?? 0) }
    }

    var academyStars: Int {
        Lesson.allCases.reduce(0) { $0 + Lesson.stars(for: lessons[$1.rawValue] ?? 0) }
    }

    func isMet(_ r: BouleSet.Requirement) -> Bool {
        switch r {
        case .none: return true
        case let .wins(n): return records.wins >= n
        case let .carreaux(n): return records.carreaux >= n
        case let .trainingStars(n): return trainingStars >= n
        case let .dayStreak(n): return records.bestDayStreak >= n
        case let .championWins(n): return records.championWins >= n
        case let .cups(n): return records.cups >= n
        case let .fannies(n): return records.fannies >= n
        }
    }

    /// A review is asked for once per version, after a win, and only from someone who has won a few matches.
    func shouldAskForReview(version: String) -> Bool {
        records.wins >= 3 && reviewAskedIn != version
    }

    /// Opens every set whose requirement is now met. Returns the new ones.
    @discardableResult
    mutating func unlockEarned() -> [BouleSet] {
        let new = BouleSet.allCases.filter { !unlocked.contains($0) && isMet($0.requirement) }
        if !new.isEmpty {
            unlocked = BouleSet.allCases.filter { unlocked.contains($0) || new.contains($0) }
        }
        return new
    }

    /// Adds a finished game to the records.
    @discardableResult
    mutating func record(_ s: MatchSummary) -> [BouleSet] {
        records.matches += 1
        records.endsWon += s.endsWon
        records.biggestEnd = max(records.biggestEnd, s.biggestEnd)
        records.carreaux += s.carreaux
        if s.won {
            records.wins += 1
            if s.fanny { records.fannies += 1 }
        }
        switch s.kind {
        case let .match(level):
            if s.won && level == .champion { records.championWins += 1 }
        case let .tournament(round):
            if s.won && Tournament.rounds[round].rival.level == .champion { records.championWins += 1 }
            if s.won {
                if round + 1 >= Tournament.rounds.count {
                    records.cups += 1
                    tournamentRound = nil
                } else {
                    tournamentRound = round + 1
                }
            } else {
                tournamentRound = nil
            }
        }
        return unlockEarned()
    }

    /// Records a training round. Returns new sets.
    @discardableResult
    mutating func recordTraining(_ w: Workshop, points: Int, carreaux: Int) -> [BouleSet] {
        training[w.rawValue] = max(training[w.rawValue] ?? 0, points)
        records.carreaux += carreaux
        return unlockEarned()
    }

    /// Records an academy lesson. Returns new sets.
    @discardableResult
    mutating func recordLesson(_ l: Lesson, points: Int, carreaux: Int = 0) -> [BouleSet] {
        lessons[l.rawValue] = max(lessons[l.rawValue] ?? 0, points)
        records.carreaux += carreaux
        return unlockEarned()
    }

    /// Records a try at the Play of the Day. The first success of the day extends the streak.
    @discardableResult
    mutating func recordDaily(day: String, achieved: Bool, carreaux: Int = 0) -> [BouleSet] {
        records.carreaux += carreaux
        if records.lastDailyPlayed != day {
            records.dailyTries = 0
            records.dailySolvedIn = nil
        }
        records.lastDailyPlayed = day
        if records.dailySolvedIn == nil {
            records.dailyTries += 1
            if achieved { records.dailySolvedIn = records.dailyTries }
        }
        if achieved && records.lastDailyWin != day {
            let gap = records.lastDailyWin.flatMap { DayKey.daysBetween($0, day) }
            records.dayStreak = gap == 1 ? records.dayStreak + 1 : 1
            records.bestDayStreak = max(records.bestDayStreak, records.dayStreak)
            records.dailyWins += 1
            records.lastDailyWin = day
        }
        return unlockEarned()
    }
}
