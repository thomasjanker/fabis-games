//
//  FlightSpecs.swift
//  fabis-games
//

import UIKit

enum PlaneStyle: Hashable {
    case biplane
    case stunt
    case jet
}

/// A selectable stunt plane.
struct PlaneSpec: Identifiable, Hashable {
    let id: String
    let name: String
    let tagline: String
    let style: PlaneStyle
    let paint: UIColor
    let accent: UIColor
    /// Cruise speed in m/s.
    let speed: Float
    /// Turn rate at full bank in rad/s.
    let turnRate: Float
    /// Pitch rate at full input in rad/s.
    let pitchRate: Float
    /// How long a looping takes in seconds (shorter = tighter loop).
    let loopDuration: Float
    let price: Int

    /// ID used for purchases in `PlayerProgress`.
    var itemID: String { "plane.\(id)" }

    var speedRating: Double { Double((speed - 25) / 30) }
    var agilityRating: Double { Double((turnRate - 0.6) / 0.7) }
    var stuntRating: Double { Double((4.2 - loopDuration) / 1.6) }

    static let all: [PlaneSpec] = [
        PlaneSpec(
            id: "libelle",
            name: "Rote Libelle",
            tagline: "Gemütlicher Doppeldecker",
            style: .biplane,
            paint: UIColor(red: 0.78, green: 0.1, blue: 0.08, alpha: 1),
            accent: UIColor(red: 0.96, green: 0.92, blue: 0.8, alpha: 1),
            speed: 30,
            turnRate: 1.15,
            pitchRate: 0.9,
            loopDuration: 3.2,
            price: 0
        ),
        PlaneSpec(
            id: "blitz",
            name: "Gelber Blitz",
            tagline: "Wendiger Kunstflieger",
            style: .stunt,
            paint: UIColor(red: 0.98, green: 0.78, blue: 0.08, alpha: 1),
            accent: UIColor(white: 0.08, alpha: 1),
            speed: 38,
            turnRate: 1.25,
            pitchRate: 1.05,
            loopDuration: 2.7,
            price: 300
        ),
        PlaneSpec(
            id: "pfeil",
            name: "Blauer Pfeil",
            tagline: "Superschneller Düsenjet",
            style: .jet,
            paint: UIColor(red: 0.08, green: 0.3, blue: 0.75, alpha: 1),
            accent: UIColor(white: 0.95, alpha: 1),
            speed: 50,
            turnRate: 0.95,
            pitchRate: 0.9,
            loopDuration: 3.4,
            price: 600
        ),
    ]
}

/// A trick the player has to fly at certain rings.
enum StuntKind: Hashable, CaseIterable {
    case roll
    case loop
    /// Two quick rolls in a row.
    case corkscrew
    /// Flying upside down for a while.
    case inverted

    var title: String {
        switch self {
        case .loop: "Looping"
        case .roll: "Rolle"
        case .corkscrew: "Schraube"
        case .inverted: "Rückenflug"
        }
    }

    var systemImage: String {
        switch self {
        case .loop: "arrow.circlepath"
        case .roll: "rotate.3d"
        case .corkscrew: "tornado"
        case .inverted: "arrow.up.arrow.down"
        }
    }

    var color: UIColor {
        switch self {
        case .loop: UIColor(red: 0.7, green: 0.25, blue: 0.95, alpha: 1)
        case .roll: UIColor(red: 0.1, green: 0.8, blue: 0.95, alpha: 1)
        case .corkscrew: UIColor(red: 0.95, green: 0.3, blue: 0.6, alpha: 1)
        case .inverted: UIColor(red: 0.25, green: 0.45, blue: 1.0, alpha: 1)
        }
    }

    /// Duration of a roll; loops depend on the plane.
    static let rollDuration: Float = 1.3
    static let corkscrewDuration: Float = 1.8
    /// Turning over, flying upside down, turning back.
    static let invertedFlip: Float = 0.6
    static let invertedHold: Float = 2.4
}

/// Something in the air the player has to fly around.
enum FlightObstacleKind: CaseIterable {
    case balloon
    case birds
    case stormCloud

    /// Collision radius in meters.
    var radius: Float {
        switch self {
        case .balloon: 5
        case .birds: 4
        case .stormCloud: 7
        }
    }
}

/// A selectable air course: a flight path with coins, stunt rings, obstacles and a finish ring.
struct FlightCourseSpec: Identifiable, Hashable {
    let id: String
    let name: String
    let tagline: String
    let theme: TrackTheme
    /// Path control points (x, altitude, z) in meters, from start to finish.
    let points: [SIMD3<Float>]
    /// Stunt rings given as position along the course (0…1).
    let stunts: [StuntRing]
    let price: Int

    struct StuntRing: Hashable {
        let at: Float
        let kind: StuntKind
    }

    var itemID: String { "course.\(id)" }

    static let all: [FlightCourseSpec] = [
        FlightCourseSpec(
            id: "waldtal",
            name: "Waldtal",
            tagline: "Sanfte Kurven über dem Wald",
            theme: .forest,
            points: [
                [0, 45, 0], [0, 47, 200], [80, 55, 400], [200, 50, 560], [260, 65, 760], [200, 75, 960],
                [60, 60, 1080], [-80, 50, 1180], [-200, 60, 1320], [-240, 70, 1520], [-160, 65, 1720],
                [-20, 55, 1840], [100, 50, 1980],
            ],
            stunts: [
                StuntRing(at: 0.14, kind: .roll), StuntRing(at: 0.32, kind: .loop), StuntRing(at: 0.5, kind: .inverted),
                StuntRing(at: 0.68, kind: .corkscrew), StuntRing(at: 0.86, kind: .loop),
            ],
            price: 0
        ),
        FlightCourseSpec(
            id: "canyon",
            name: "Canyonflug",
            tagline: "Tief durch die rote Wüste",
            theme: .desert,
            points: [
                [0, 35, 0], [0, 35, 180], [-90, 33, 340], [-60, 40, 520], [60, 35, 640], [180, 45, 760],
                [200, 50, 960], [100, 43, 1120], [-40, 35, 1200], [-180, 40, 1300], [-260, 50, 1480],
                [-200, 45, 1680], [-60, 40, 1760], [80, 35, 1860],
            ],
            stunts: [
                StuntRing(at: 0.12, kind: .roll), StuntRing(at: 0.27, kind: .corkscrew), StuntRing(at: 0.42, kind: .loop),
                StuntRing(at: 0.57, kind: .inverted), StuntRing(at: 0.72, kind: .roll), StuntRing(at: 0.87, kind: .loop),
            ],
            price: 250
        ),
        FlightCourseSpec(
            id: "gipfel",
            name: "Gipfelrunde",
            tagline: "Hoch hinaus über die Berge",
            theme: .snow,
            points: [
                [0, 80, 0], [0, 85, 200], [60, 105, 380], [180, 120, 500], [300, 100, 640], [320, 80, 840],
                [220, 95, 1000], [80, 115, 1080], [-80, 100, 1160], [-200, 80, 1300], [-220, 105, 1500],
                [-120, 120, 1660], [20, 100, 1760], [140, 85, 1880],
            ],
            stunts: [
                StuntRing(at: 0.1, kind: .loop), StuntRing(at: 0.21, kind: .roll), StuntRing(at: 0.32, kind: .inverted),
                StuntRing(at: 0.43, kind: .corkscrew), StuntRing(at: 0.54, kind: .loop), StuntRing(at: 0.65, kind: .roll),
                StuntRing(at: 0.76, kind: .corkscrew), StuntRing(at: 0.88, kind: .inverted),
            ],
            price: 450
        ),
    ]
}
