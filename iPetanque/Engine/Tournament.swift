import Foundation

/// The rivals, each with a name, a level and a home ground.
enum RivalPersona: String, Codable, CaseIterable, Identifiable, Sendable {
    case joaquim, chico, odete, marcel

    var id: String { rawValue }

    var name: String {
        switch self {
        case .joaquim: return "Sr. Joaquim"
        case .chico: return "Ti Chico"
        case .odete: return "Dona Odete"
        case .marcel: return "Marcel"
        }
    }

    var level: RivalLevel {
        switch self {
        case .joaquim: return .beginner
        case .chico, .odete: return .club
        case .marcel: return .champion
        }
    }

    /// How this rival likes to play. The hand comes from the level; this is the head.
    var temperament: Temperament {
        switch self {
        case .joaquim: return Temperament(jackDistance: 6.4...7.6)
        case .chico: return Temperament(jackDistance: 8.2...9.4, shootWithin: 0.9, shootBonus: 1.6)
        case .odete: return Temperament(jackDistance: 6.6...8.2, shootWithin: 0.12, shootBonus: -0.3, highLobBonus: 0.15)
        case .marcel: return Temperament()
        }
    }

    static func forLevel(_ level: RivalLevel) -> RivalPersona {
        switch level {
        case .beginner: return .joaquim
        case .club: return .odete
        case .champion: return .marcel
        }
    }
}

/// The taste of a rival: where it wants the jack and how easily it shoots.
struct Temperament: Equatable, Sendable {
    var jackDistance: ClosedRange<Double> = 6.6...9.4
    /// Looks at shooting when the point is this close to the jack, metres. Nil leaves it to the level.
    var shootWithin: Double?
    /// Added to what it expects from a shot, in points: a taste for shooting, or a dislike.
    var shootBonus = 0.0
    var highLobBonus = 0.0
}

struct TournamentRound: Equatable, Sendable {
    var index: Int
    var terrain: TerrainKind
    var rival: RivalPersona
}

/// The Algarve Tournament: a group game, quarter-final, semi-final and final, across the terrains.
enum Tournament {
    static let rounds: [TournamentRound] = [
        TournamentRound(index: 0, terrain: .square, rival: .joaquim),
        TournamentRound(index: 1, terrain: .garden, rival: .chico),
        TournamentRound(index: 2, terrain: .pines, rival: .odete),
        TournamentRound(index: 3, terrain: .beach, rival: .marcel),
    ]

    /// Tournament games are played to 7, so a run fits in one sitting.
    static let target = 7
}
