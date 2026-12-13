//
//  CarSpec.swift
//  fabis-games
//

import UIKit

/// The basic body shape the car factory builds.
enum CarBodyStyle: Hashable {
    case hatchback
    case suv
    case coupe
    /// High off-road vehicle with big tyres, only used in the off-road mode.
    case jeep
    /// Light open buggy with a roll cage.
    case buggy
    /// Pick-up truck on giant wheels.
    case monster
}

/// Describes a selectable rally car: its look and its driving characteristics.
struct CarSpec: Identifiable, Hashable {
    let id: String
    let name: String
    let tagline: String
    let bodyStyle: CarBodyStyle
    let paint: UIColor
    let stripe: UIColor
    let number: Int

    /// Top speed on the road in km/h.
    let topSpeedKmh: Float
    /// Engine acceleration in m/s².
    let acceleration: Float
    /// How strongly the tyres resist sliding sideways (higher = less drift).
    let grip: Float
    /// Maximum yaw rate in rad/s.
    let steering: Float
    /// How well the car copes with driving next to the track (0…1).
    let offroad: Float
    /// Price in coins; 0 means the car is available from the start.
    let price: Int

    var topSpeed: Float { topSpeedKmh / 3.6 }

    // Normalized values (0…1) for the stat bars in the menu.
    var speedRating: Double { Double((topSpeedKmh - 120) / 80) }
    var accelerationRating: Double { Double((acceleration - 5) / 6) }
    var handlingRating: Double { Double((grip - 2.5) / 4) }
    var offroadRating: Double { Double(offroad) }

    /// The off-road vehicle for climbing mountains.
    static let offroader = CarSpec(
        id: "bergziege",
        name: "Bergziege 4x4",
        tagline: "Geländewagen für steile Berge",
        bodyStyle: .jeep,
        paint: UIColor(red: 0.3, green: 0.58, blue: 0.12, alpha: 1),
        stripe: UIColor(white: 0.1, alpha: 1),
        number: 4,
        topSpeedKmh: 110,
        acceleration: 8.5,
        grip: 7,
        steering: 1.8,
        offroad: 1,
        price: 0
    )

    /// All vehicles for the off-road mode.
    static let offroadCars: [CarSpec] = [
        offroader,
        CarSpec(
            id: "duenenfloh",
            name: "Dünenfloh",
            tagline: "Flinker Buggy für Sand und Sprünge",
            bodyStyle: .buggy,
            paint: UIColor(red: 0.98, green: 0.75, blue: 0.05, alpha: 1),
            stripe: UIColor(red: 0.1, green: 0.3, blue: 0.85, alpha: 1),
            number: 9,
            topSpeedKmh: 150,
            acceleration: 11,
            grip: 5.5,
            steering: 2.1,
            offroad: 0.85,
            price: 300
        ),
        CarSpec(
            id: "riesenrad",
            name: "Monster-Truck",
            tagline: "Riesenräder – übersteht auch harte Landungen",
            bodyStyle: .monster,
            paint: UIColor(red: 0.55, green: 0.1, blue: 0.75, alpha: 1),
            stripe: UIColor(red: 1, green: 0.45, blue: 0.0, alpha: 1),
            number: 13,
            topSpeedKmh: 120,
            acceleration: 10,
            grip: 8,
            steering: 1.5,
            offroad: 1,
            price: 600
        ),
    ]

    /// Landing faster than this (m/s downwards) wrecks the vehicle.
    var crashSpeed: Float { bodyStyle == .monster ? 23 : 17 }

    static let all: [CarSpec] = [
        CarSpec(
            id: "blitz",
            name: "Blitz R5",
            tagline: "Wendiger Rallye-Klassiker",
            bodyStyle: .hatchback,
            paint: UIColor(red: 0.78, green: 0.06, blue: 0.08, alpha: 1),
            stripe: UIColor(white: 0.97, alpha: 1),
            number: 7,
            topSpeedKmh: 165,
            acceleration: 9.5,
            grip: 5.0,
            steering: 1.9,
            offroad: 0.6,
            price: 0
        ),
        CarSpec(
            id: "sandsturm",
            name: "Sandsturm 4x4",
            tagline: "Robuster Geländewagen",
            bodyStyle: .suv,
            paint: UIColor(red: 0.93, green: 0.55, blue: 0.10, alpha: 1),
            stripe: UIColor(white: 0.12, alpha: 1),
            number: 23,
            topSpeedKmh: 145,
            acceleration: 8.0,
            grip: 6.0,
            steering: 1.6,
            offroad: 0.95,
            price: 250
        ),
        CarSpec(
            id: "polar",
            name: "Polar GT",
            tagline: "Schneller Sportwagen",
            bodyStyle: .coupe,
            paint: UIColor(red: 0.05, green: 0.28, blue: 0.72, alpha: 1),
            stripe: UIColor(red: 1.0, green: 0.82, blue: 0.05, alpha: 1),
            number: 1,
            topSpeedKmh: 195,
            acceleration: 10.5,
            grip: 4.0,
            steering: 1.8,
            offroad: 0.3,
            price: 500
        ),
    ]
}
