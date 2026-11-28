//
//  TrackSpec.swift
//  fabis-games
//

import simd

/// The landscape a track is placed in. Controls colours, textures and scenery.
enum TrackTheme: Hashable {
    case forest
    case desert
    case snow
}

/// Describes a selectable rally stage.
struct TrackSpec: Identifiable, Hashable {
    let id: String
    let name: String
    let tagline: String
    let theme: TrackTheme
    /// Closed loop of control points (x, z) in meters. A smooth spline runs through them.
    let controlPoints: [SIMD2<Float>]
    let roadWidth: Float
    let laps: Int
    /// Grip multiplier of the road surface (1 = dry gravel, lower = slippery).
    let roadGrip: Float
    /// Price in coins; 0 means the track is available from the start.
    let price: Int

    static let all: [TrackSpec] = [
        TrackSpec(
            id: "wald",
            name: "Waldpiste",
            tagline: "Schotter zwischen hohen Tannen",
            theme: .forest,
            controlPoints: [
                [0, 0], [100, -20], [190, 10], [240, 90], [210, 170], [130, 190],
                [90, 260], [0, 290], [-90, 250], [-120, 170], [-60, 120],
                [-130, 60], [-90, -10],
            ],
            roadWidth: 11,
            laps: 3,
            roadGrip: 1.0,
            price: 0
        ),
        TrackSpec(
            id: "wueste",
            name: "Wüstenrallye",
            tagline: "Schnelle Kurven durch heißen Sand",
            theme: .desert,
            controlPoints: [
                [0, 0], [160, -30], [300, 20], [360, 140], [300, 260], [160, 300],
                [40, 240], [-40, 300], [-180, 280], [-260, 160], [-220, 40],
                [-120, -20],
            ],
            roadWidth: 13,
            laps: 3,
            roadGrip: 0.9,
            price: 200
        ),
        TrackSpec(
            id: "schnee",
            name: "Schneepass",
            tagline: "Rutschige Haarnadelkurven",
            theme: .snow,
            controlPoints: [
                [0, 0], [80, -10], [140, 40], [120, 110], [50, 120], [30, 180],
                [100, 230], [60, 300], [-40, 310], [-110, 250], [-80, 180],
                [-140, 120], [-120, 40], [-60, 10],
            ],
            roadWidth: 11,
            laps: 3,
            roadGrip: 0.6,
            price: 400
        ),
    ]
}

// MARK: - Theme visuals

extension TrackTheme {
    var groundColor: SIMD3<Float> {
        switch self {
        case .forest: [0.24, 0.36, 0.13]
        case .desert: [0.86, 0.68, 0.45]
        case .snow: [0.93, 0.95, 0.99]
        }
    }

    /// Alternative ground colour used for patches (dry grass, darker sand, …).
    var groundPatchColor: SIMD3<Float> {
        switch self {
        case .forest: [0.45, 0.43, 0.20]
        case .desert: [0.76, 0.55, 0.35]
        case .snow: [0.82, 0.86, 0.94]
        }
    }

    var roadColor: SIMD3<Float> {
        switch self {
        case .forest: [0.56, 0.50, 0.41]
        case .desert: [0.70, 0.50, 0.34]
        case .snow: [0.86, 0.88, 0.92]
        }
    }

    /// Colour of the wheel ruts driven into the road surface.
    var rutColor: SIMD3<Float> {
        switch self {
        case .forest: [0.42, 0.37, 0.30]
        case .desert: [0.58, 0.40, 0.27]
        case .snow: [0.55, 0.55, 0.56]
        }
    }

    var skyZenith: SIMD3<Float> {
        switch self {
        case .forest: [0.20, 0.42, 0.85]
        case .desert: [0.25, 0.50, 0.92]
        case .snow: [0.38, 0.55, 0.82]
        }
    }

    var skyHorizon: SIMD3<Float> {
        switch self {
        case .forest: [0.72, 0.83, 0.95]
        case .desert: [0.96, 0.88, 0.74]
        case .snow: [0.88, 0.91, 0.96]
        }
    }

    /// Amount of cloud cover in the sky (0…1).
    var cloudiness: Float {
        switch self {
        case .forest: 0.55
        case .desert: 0.15
        case .snow: 0.75
        }
    }

    /// Ground roughness used for the material; snow is a bit shinier.
    var groundRoughness: Float {
        switch self {
        case .forest: 0.95
        case .desert: 0.9
        case .snow: 0.6
        }
    }

    /// Height of the surrounding hills in meters.
    var hillHeight: Float {
        switch self {
        case .forest: 45
        case .desert: 30
        case .snow: 90
        }
    }

    var sunIntensity: Float {
        switch self {
        case .forest: 3200
        case .desert: 4200
        case .snow: 2800
        }
    }
}
