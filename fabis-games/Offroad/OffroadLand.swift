//
//  OffroadLand.swift
//  fabis-games
//
//  The landscapes of the off-road mode. Heights are analytic functions, so the
//  physics and the mesh always agree. Hills can be driven up (even on stone),
//  but mesas and canyons have sheer cliffs you can fall down.
//

import simd

/// A selectable off-road landscape.
enum OffroadLand: String, CaseIterable, Identifiable {
    case mountains
    case beach
    case canyon

    var id: String { rawValue }
    var itemID: String { "offroad.\(rawValue)" }

    var name: String {
        switch self {
        case .mountains: "Bergland"
        case .beach: "Strand-Insel"
        case .canyon: "Wüsten-Canyon"
        }
    }

    var tagline: String {
        switch self {
        case .mountains: "Almwiesen, Gipfel und Felswände"
        case .beach: "Sand, Dünen, Klippen und Meer"
        case .canyon: "Rote Tafelberge und eine tiefe Schlucht"
        }
    }

    var price: Int {
        switch self {
        case .mountains: 0
        case .beach: 300
        case .canyon: 500
        }
    }

    /// What the targets are called in this landscape.
    var goalTitle: String {
        switch self {
        case .mountains: "GIPFEL"
        case .beach: "SCHÄTZE"
        case .canyon: "FAHNEN"
        }
    }

    var systemImage: String {
        switch self {
        case .mountains: "mountain.2.fill"
        case .beach: "beach.umbrella.fill"
        case .canyon: "sun.max.fill"
        }
    }
}

/// Geometry of one landscape: gentle hills, mesas with cliffs and ramps, and canyons.
struct OffroadTerrain {
    /// An elongated hill: drivable all around, steeper across its short axis.
    struct Hill {
        let center: SIMD2<Float>
        let height: Float
        let longRadius: Float
        let shortRadius: Float
        let angle: Float
        var axis: SIMD2<Float> { [cos(angle), sin(angle)] }
    }

    /// A flat-topped rock with cliffs all around and one ramp leading up.
    struct Mesa {
        let center: SIMD2<Float>
        let height: Float
        let radius: Float
        /// Width of the cliff; small values make sheer walls.
        let edge: Float
        /// Direction the ramp points away from the mesa.
        let rampAngle: Float
        let rampLength: Float
        let rampWidth: Float
        var rampAxis: SIMD2<Float> { [cos(rampAngle), sin(rampAngle)] }
    }

    /// A deep gorge with steep walls; its ends slope gently, so you can drive in.
    struct Canyon {
        let start: SIMD2<Float>
        let end: SIMD2<Float>
        let width: Float
        let depth: Float
        let edge: Float
        let rampLength: Float
    }

    struct Goal {
        let name: String
        let position: SIMD2<Float>
    }

    /// Steeper than this (tan of about 55°) is a cliff: a wall from below, a drop from above.
    static let cliffLimit: Float = 1.43
    /// The car can drive anywhere inside this square.
    static let limit: Float = 360

    let land: OffroadLand
    let hills: [Hill]
    let mesas: [Mesa]
    let canyons: [Canyon]
    let goals: [Goal]
    let start: SIMD2<Float>
    let startHeading: Float
    /// Sea level on the beach; `nil` where there is no water.
    let waterLevel: Float?

    init(land: OffroadLand) {
        self.land = land
        switch land {
        case .mountains:
            hills = [
                Hill(center: [-150, 0], height: 60, longRadius: 100, shortRadius: 62, angle: 0.3),
                Hill(center: [170, -70], height: 105, longRadius: 125, shortRadius: 58, angle: -0.6),
                Hill(center: [30, 190], height: 130, longRadius: 165, shortRadius: 75, angle: 0.2),
                Hill(center: [-60, -170], height: 22, longRadius: 60, shortRadius: 40, angle: 1.0),
            ]
            mesas = [
                // A rock tower on top of the big mountain.
                Mesa(center: [30, 190], height: 25, radius: 24, edge: 4, rampAngle: 0.2 + .pi, rampLength: 65, rampWidth: 6),
                Mesa(center: [-225, 205], height: 48, radius: 42, edge: 6, rampAngle: -0.9, rampLength: 105, rampWidth: 7),
                Mesa(center: [235, 165], height: 55, radius: 38, edge: 6, rampAngle: -2.0, rampLength: 115, rampWidth: 7),
                Mesa(center: [-260, -200], height: 22, radius: 35, edge: 4, rampAngle: 0.6, rampLength: 60, rampWidth: 8),
            ]
            canyons = []
            goals = [
                Goal(name: "Kuhalm", position: [-150, 0]),
                Goal(name: "Adlerhorst", position: [170, -70]),
                Goal(name: "Großer Zacken", position: [30, 190]),
                Goal(name: "Felsnase", position: [-225, 205]),
                Goal(name: "Donnerkopf", position: [235, 165]),
            ]
            start = [0, -300]
            startHeading = 0
            waterLevel = nil
        case .beach:
            hills = [
                Hill(center: [60, 110], height: 34, longRadius: 85, shortRadius: 55, angle: 0.8),
                Hill(center: [-120, 60], height: 10, longRadius: 60, shortRadius: 35, angle: 0.2),
            ]
            mesas = [
                // Cliffs dropping straight into the sea.
                Mesa(center: [-225, -110], height: 24, radius: 60, edge: 5, rampAngle: 0.25, rampLength: 70, rampWidth: 8),
                Mesa(center: [170, -150], height: 16, radius: 34, edge: 4, rampAngle: 2.6, rampLength: 50, rampWidth: 7),
                Mesa(center: [200, 190], height: 20, radius: 45, edge: 5, rampAngle: -2.4, rampLength: 60, rampWidth: 7),
            ]
            canyons = []
            goals = [
                Goal(name: "Leuchtturm", position: [60, 110]),
                Goal(name: "Möwenklippe", position: [-225, -110]),
                Goal(name: "Piratenfelsen", position: [170, -150]),
                Goal(name: "Muschelbucht", position: [-60, 250]),
                Goal(name: "Seeräuberkap", position: [200, 190]),
            ]
            start = [0, -215]
            startHeading = 0
            waterLevel = 0
        case .canyon:
            hills = [
                Hill(center: [-200, 170], height: 30, longRadius: 90, shortRadius: 55, angle: -0.4),
            ]
            mesas = [
                Mesa(center: [-170, -150], height: 32, radius: 48, edge: 5, rampAngle: 0.4, rampLength: 85, rampWidth: 7),
                Mesa(center: [190, 210], height: 40, radius: 40, edge: 5, rampAngle: -2.2, rampLength: 95, rampWidth: 7),
                Mesa(center: [230, -170], height: 26, radius: 36, edge: 4, rampAngle: 2.2, rampLength: 65, rampWidth: 6),
                Mesa(center: [-40, 260], height: 22, radius: 30, edge: 4, rampAngle: -1.4, rampLength: 55, rampWidth: 6),
            ]
            canyons = [
                Canyon(start: [-260, 40], end: [240, 60], width: 34, depth: 26, edge: 5, rampLength: 70),
            ]
            goals = [
                Goal(name: "Roter Turm", position: [-170, -150]),
                Goal(name: "Adlerfels", position: [190, 210]),
                Goal(name: "Sonnenhügel", position: [-200, 170]),
                Goal(name: "Schlucht", position: [-10, 50]),
                Goal(name: "Kaktusberg", position: [230, -170]),
            ]
            start = [0, -300]
            startHeading = 0
            waterLevel = nil
        }
    }

    // MARK: - Height

    func height(_ x: Float, _ z: Float) -> Float {
        let p = SIMD2<Float>(x, z)
        var y = base(x, z)
        for hill in hills {
            let d = p - hill.center
            let u = dot(d, hill.axis)
            let v = dot(d, SIMD2(-hill.axis.y, hill.axis.x))
            y += hill.height * exp(-(u * u / (hill.longRadius * hill.longRadius) + v * v / (hill.shortRadius * hill.shortRadius)))
        }
        for mesa in mesas {
            y += mesaHeight(mesa, at: p)
        }
        for canyon in canyons {
            y -= canyonDepth(canyon, at: p)
        }
        return y
    }

    func height(at p: SIMD2<Float>) -> Float { height(p.x, p.y) }

    /// Uphill direction; its length is the tangent of the slope angle.
    func gradient(at p: SIMD2<Float>) -> SIMD2<Float> {
        let e: Float = 0.4
        return [(height(p.x + e, p.y) - height(p.x - e, p.y)) / (2 * e),
                (height(p.x, p.y + e) - height(p.x, p.y - e)) / (2 * e)]
    }

    func isUnderwater(_ p: SIMD2<Float>, depth: Float = 0) -> Bool {
        guard let waterLevel else { return false }
        return height(at: p) < waterLevel - depth
    }

    private func base(_ x: Float, _ z: Float) -> Float {
        switch land {
        case .mountains:
            return 4 * sin(x / 60) * cos(z / 75) + 2 * sin((x + z) / 37) + ring(x, z)
        case .canyon:
            return 2.5 * sin(x / 41) * sin(z / 53) + 1.5 * sin((x - z) / 29) + ring(x, z)
        case .beach:
            // An island: beach all around, dunes inland, the sea floor outside.
            let angle = atan2(z, x)
            let radius = 300 + 22 * sin(angle * 3 + 0.5) + 12 * sin(angle * 7)
            let d = (x * x + z * z).squareRoot()
            let land = Self.smoothstep(radius + 30, radius - 70, d)
            let dunes = (2.2 * sin(x / 23) * sin(z / 31) + 1.5 * sin((x + z) / 17)) * Self.smoothstep(radius - 20, radius - 80, d)
            return -5 + land * 11 + dunes
        }
    }

    /// Distant mountains with an uneven skyline that keep the car in.
    private func ring(_ x: Float, _ z: Float) -> Float {
        var y: Float = 0
        for (d, along) in [(abs(x), z), (abs(z), x)] where d > 340 {
            let high: Float = land == .mountains ? 1.7 : 1
            let peak = (85 + 40 * sin(along / 45) + 25 * sin(along / 19 + 1)) * high
            y += min(0.02 * high * (d - 340) * (d - 340), peak)
        }
        return y
    }

    private func mesaHeight(_ mesa: Mesa, at p: SIMD2<Float>) -> Float {
        let offset = p - mesa.center
        let d = length(offset)
        guard d < mesa.radius * 1.3 + mesa.rampLength + mesa.edge + 20 else { return 0 }
        // Wobbly outline so the rock doesn't look like a perfect circle.
        func outline(_ angle: Float) -> Float {
            mesa.radius * (1 + 0.1 * sin(angle * 3 + mesa.center.x) + 0.05 * sin(angle * 7 + mesa.center.y))
        }
        let radius = outline(atan2(offset.y, offset.x))
        var h = mesa.height * Self.smoothstep(radius + mesa.edge, radius, d)
        // The ramp: a narrow road with drops on both sides. It only starts to descend
        // beyond the cliff edge, so there is no step where it meets the top.
        let along = dot(offset, mesa.rampAxis)
        let across = abs(dot(offset, SIMD2(-mesa.rampAxis.y, mesa.rampAxis.x)))
        let top = outline(mesa.rampAngle) * 1.12 + mesa.edge
        if along > 0, along < top + mesa.rampLength + 2 {
            let rise = mesa.height * min(max((top + mesa.rampLength - along) / mesa.rampLength, 0), 1)
            let sides = Self.smoothstep(mesa.rampWidth + mesa.edge * 0.7, mesa.rampWidth, across)
            h = max(h, rise * sides)
        }
        return h
    }

    private func canyonDepth(_ canyon: Canyon, at p: SIMD2<Float>) -> Float {
        let line = canyon.end - canyon.start
        let lengthSquared = length_squared(line)
        let t = min(max(dot(p - canyon.start, line) / lengthSquared, 0), 1)
        let along = t * lengthSquared.squareRoot()
        let total = lengthSquared.squareRoot()
        let across = distance(p, canyon.start + line * t)
        // Sheer walls on the sides, gentle slopes at both ends.
        let walls = Self.smoothstep(canyon.width / 2 + canyon.edge, canyon.width / 2, across + 4 * sin(along / 23))
        let ends = min(along, total - along) / canyon.rampLength
        return canyon.depth * walls * min(max(ends, 0), 1)
    }

    // MARK: - Coins

    /// Coins along the ways up: hill backs, mesa ramps and the canyon floor.
    func coinPositions() -> [SIMD3<Float>] {
        var points: [SIMD2<Float>] = []
        for hill in hills {
            for side: Float in [-1, 1] {
                for t in stride(from: Float(14), to: hill.longRadius * 1.4, by: 13) {
                    points.append(hill.center + hill.axis * side * t)
                }
            }
        }
        for mesa in mesas {
            for t in stride(from: Float(0), to: mesa.radius + mesa.rampLength, by: 11) {
                points.append(mesa.center + mesa.rampAxis * t)
            }
        }
        for canyon in canyons {
            for t in stride(from: Float(0.05), to: 0.96, by: 0.04) {
                points.append(canyon.start + (canyon.end - canyon.start) * t)
            }
        }
        // Keep coins apart, on dry land and not on cliffs.
        var result: [SIMD3<Float>] = []
        for p in points where abs(p.x) < 330 && abs(p.y) < 330 && !isUnderwater(p, depth: -0.3)
            && length(gradient(at: p)) < 0.9
            && !result.contains(where: { distance_squared(SIMD2($0.x, $0.z), p) < 64 }) {
            result.append([p.x, height(at: p) + 1.3, p.y])
        }
        return result
    }

    static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }
}
