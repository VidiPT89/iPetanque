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

    static func forLevel(_ level: RivalLevel) -> RivalPersona {
        switch level {
        case .beginner: return .joaquim
        case .club: return .odete
        case .champion: return .marcel
        }
    }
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
