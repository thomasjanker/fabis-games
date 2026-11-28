//
//  FlightCourseGeometry.swift
//  fabis-games
//

import simd

/// The sampled flight path of a course, its rings, coins and the landscape below it.
struct FlightCourseGeometry {
    struct Ring {
        let center: SIMD3<Float>
        /// Flight direction through the ring.
        let normal: SIMD3<Float>
        let stunt: StuntKind?
    }

    let points: [SIMD3<Float>]
    let tangents: [SIMD3<Float>]
    /// Distance along the path at each sample.
    let distances: [Float]
    let length: Float
    let rings: [Ring]
    /// Positions of the coins to collect.
    let coins: [SIMD3<Float>]
    /// Obstacles sitting on the ideal line between the coin trails.
    let obstacles: [(position: SIMD3<Float>, kind: FlightObstacleKind)]
    let center: SIMD2<Float>
    /// Largest horizontal distance of the path from `center`.
    let radius: Float

    static let ringRadius: Float = 7

    private let theme: TrackTheme
    private let hillNoise = ValueNoise(size: 64, seed: 2718)
    private let coarse: [SIMD3<Float>]

    init(spec: FlightCourseSpec, samplesPerSegment: Int = 20) {
        var control = spec.points
        // Extend both ends so the open spline passes through the first and last point.
        control.insert(2 * control[0] - control[1], at: 0)
        control.append(2 * control[control.count - 1] - control[control.count - 2])

        var points: [SIMD3<Float>] = []
        for i in 1..<(control.count - 2) {
            for step in 0..<samplesPerSegment {
                let t = Float(step) / Float(samplesPerSegment)
                points.append(Self.catmullRom(control[i - 1], control[i], control[i + 1], control[i + 2], t))
            }
        }
        points.append(control[control.count - 2])

        var tangents: [SIMD3<Float>] = []
        var distances: [Float] = []
        var total: Float = 0
        for i in points.indices {
            let previous = points[max(i - 1, 0)]
            let next = points[min(i + 1, points.count - 1)]
            tangents.append(normalize(next - previous))
            distances.append(total)
            if i + 1 < points.count { total += distance(points[i], points[i + 1]) }
        }

        self.points = points
        self.tangents = tangents
        self.distances = distances
        self.length = total
        self.theme = spec.theme
        self.coarse = stride(from: 0, to: points.count, by: 3).map { points[$0] }

        let flat = points.map { SIMD2<Float>($0.x, $0.z) }
        let center = flat.reduce(SIMD2<Float>.zero, +) / Float(flat.count)
        self.center = center
        self.radius = flat.map { distance($0, center) }.max() ?? 200

        // A ring at every stunt spot, plus the finish ring at the end.
        let stuntDistances = spec.stunts.map { (distance: $0.at * total, kind: $0.kind) }.sorted { $0.distance < $1.distance }
        func sampleIndex(at distanceAlong: Float) -> Int {
            distances.lastIndex(where: { $0 <= distanceAlong }) ?? 0
        }
        var rings = stuntDistances.map { stunt in
            let i = sampleIndex(at: stunt.distance)
            return Ring(center: points[i], normal: tangents[i], stunt: stunt.kind)
        }
        let finish = sampleIndex(at: total - 10)
        rings.append(Ring(center: points[finish], normal: tangents[finish], stunt: nil))
        self.rings = rings

        // Coin trails between the stunt spots, gently snaking left/right and up/down.
        var coins: [SIMD3<Float>] = []
        var obstacles: [(position: SIMD3<Float>, kind: FlightObstacleKind)] = []
        var trailStart: Float = 70
        var trail = 0
        while trailStart < total - 60 {
            let nearStunt = stuntDistances.contains { trailStart > $0.distance - 45 && trailStart < $0.distance + 70 }
            // Every second gap between two coin trails holds an obstacle (not right at the start).
            let obstacleDistance = trailStart + 54
            let obstacleNearStunt = stuntDistances.contains { obstacleDistance > $0.distance - 60 && obstacleDistance < $0.distance + 90 }
            if trail % 2 == 1, !obstacleNearStunt, obstacleDistance < total - 80 {
                let i = sampleIndex(at: obstacleDistance)
                let kinds: [FlightObstacleKind] = switch spec.theme {
                case .forest: [.balloon, .birds]
                case .desert: [.balloon, .stormCloud, .birds]
                case .snow: [.stormCloud, .balloon]
                }
                obstacles.append((points[i], kinds[obstacles.count % kinds.count]))
            }
            if !nearStunt {
                let lateral: Float = [0, 4.5, -4.5, 2.5, -2.5][trail % 5]
                let lift: Float = [0, 2, -2][trail % 3]
                for k in 0..<5 {
                    let d = trailStart + Float(k) * 7
                    let i = sampleIndex(at: d)
                    let side = normalize(cross(tangents[i], [0, 1, 0]))
                    let wave = sin(Float(k) / 4 * .pi)
                    coins.append(points[i] + side * lateral * wave + SIMD3<Float>(0, lift * wave, 0))
                }
                trail += 1
            }
            trailStart += 80
        }
        self.coins = coins
        self.obstacles = obstacles
    }

    /// Index of the path sample closest to `p` and the distance along the path there.
    func nearest(to p: SIMD3<Float>) -> (index: Int, progress: Float) {
        var best = 0
        var bestDistance = Float.greatestFiniteMagnitude
        for i in points.indices {
            let d = distance_squared(points[i], p)
            if d < bestDistance {
                bestDistance = d
                best = i
            }
        }
        return (best, distances[best])
    }

    /// Point on the path at a distance along it (clamped to the ends).
    func point(atDistance d: Float) -> SIMD3<Float> {
        let clamped = min(max(d, 0), length)
        let i = distances.lastIndex(where: { $0 <= clamped }) ?? 0
        guard i + 1 < points.count else { return points[i] }
        let t = (clamped - distances[i]) / max(distances[i + 1] - distances[i], 0.001)
        return simd_mix(points[i], points[i + 1], SIMD3(repeating: t))
    }

    /// Ground height. Hills and mountains, but always well below the flight path.
    func terrainHeight(at p: SIMD2<Float>) -> Float {
        let n = hillNoise.sample(p.x / 160, p.y / 160) * 0.6
            + hillNoise.sample(p.x / 60 + 11, p.y / 60 + 7) * 0.3
            + hillNoise.sample(p.x / 22 + 5, p.y / 22 + 31) * 0.1
        var height: Float
        switch theme {
        case .forest:
            height = max(n - 0.2, 0) * 110
        case .desert:
            // Stepped terraces look like the walls of a canyon.
            let terraced = (max(n - 0.25, 0) * 5).rounded(.down) / 5
            height = terraced * 170
        case .snow:
            height = max(n - 0.15, 0) * 260
        }

        // Keep a safe gap below the nearby flight path.
        var nearestDistance = Float.greatestFiniteMagnitude
        var pathAltitude: Float = 0
        for sample in coarse {
            let d = distance_squared(SIMD2(sample.x, sample.z), p)
            if d < nearestDistance {
                nearestDistance = d
                pathAltitude = sample.y
            }
        }
        let cap = pathAltitude - 28 + max(0, nearestDistance.squareRoot() - 50) * 1.1
        height = max(min(height, cap), 0)

        // Mountains around the edge of the world.
        let ring = smoothstep(radius + 300, radius + 900, distance(p, center))
        return height + ring * 220
    }

    private static func catmullRom(_ p0: SIMD3<Float>, _ p1: SIMD3<Float>, _ p2: SIMD3<Float>, _ p3: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        let t2 = t * t
        let t3 = t2 * t
        let a = 2 * p1
        let b = (p2 - p0) * t
        let c = (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
        let d = (-p0 + 3 * p1 - 3 * p2 + p3) * t3
        return 0.5 * (a + b + c + d)
    }
}
