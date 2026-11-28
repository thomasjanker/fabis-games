//
//  ObstacleSetting.swift
//  fabis-games
//

/// Whether a game is played with obstacles (animals, balloons, …) or without.
enum ObstacleSetting: String, CaseIterable, Identifiable {
    case on
    case off

    /// `@AppStorage` keys, one per game.
    static let rallyKey = "rallyObstacles"
    static let flightKey = "flightObstacles"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .on: "Mit"
        case .off: "Ohne"
        }
    }

    var systemImage: String {
        switch self {
        case .on: "exclamationmark.triangle.fill"
        case .off: "checkmark.shield.fill"
        }
    }
}
