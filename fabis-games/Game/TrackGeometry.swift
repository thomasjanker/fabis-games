//
//  TrackGeometry.swift
//  fabis-games
//

import simd

/// The sampled centre line of a track plus helpers to query it.
/// All 2D positions are (x, z) on the ground plane.
struct TrackGeometry {
    let points: [SIMD2<Float>]
    let tangents: [SIMD2<Float>]
    /// Distance along the track at each sample.
    let distances: [Float]
    let length: Float
    let halfWidth: Float
    let center: SIMD2<Float>
    /// Largest distance of the centre line from `center`.
    let radius: Float

    private let hillNoise = ValueNoise(size: 64, seed: 314)
    private let hillHeight: Float
    /// Every few samples, used for quick (approximate) distance queries.
    private let coarsePoints: [SIMD2<Float>]

    init(spec: TrackSpec, samplesPerSegment: Int = 24) {
        let control = spec.controlPoints
        let count = control.count
        var points: [SIMD2<Float>] = []
        for i in 0..<count {
            let p0 = control[(i - 1 + count) % count]
            let p1 = control[i]
            let p2 = control[(i + 1) % count]
            let p3 = control[(i + 2) % count]
            for step in 0..<samplesPerSegment {
                let t = Float(step) / Float(samplesPerSegment)
                points.append(Self.catmullRom(p0, p1, p2, p3, t))
            }
        }

        var tangents: [SIMD2<Float>] = []
        var distances: [Float] = []
        var total: Float = 0
        for i in points.indices {
            let previous = points[(i - 1 + points.count) % points.count]
            let next = points[(i + 1) % points.count]
            tangents.append(normalize(next - previous))
            distances.append(total)
            total += distance(points[i], next)
        }

        let center = points.reduce(SIMD2<Float>.zero, +) / Float(points.count)
        self.points = points
        self.tangents = tangents
        self.distances = distances
        self.length = total
        self.halfWidth = spec.roadWidth / 2
        self.center = center
        self.radius = points.map { distance($0, center) }.max() ?? 100
        self.hillHeight = spec.theme.hillHeight
        self.coarsePoints = stride(from: 0, to: points.count, by: 3).map { points[$0] }
    }

    /// Perpendicular pointing to the left of the driving direction at sample `i`.
    func normal(at i: Int) -> SIMD2<Float> {
        let t = tangents[i]
        return SIMD2<Float>(-t.y, t.x)
    }

    /// Finds the closest point on the centre line.
    /// - Returns: The segment index, the distance from the centre line and the distance along the track.
    func nearest(to p: SIMD2<Float>) -> (index: Int, distance: Float, progress: Float) {
        var bestIndex = 0
        var bestDistance = Float.greatestFiniteMagnitude
        var bestT: Float = 0
        for i in points.indices {
            let a = points[i]
            let b = points[(i + 1) % points.count]
            let ab = b - a
            let t = min(max(dot(p - a, ab) / max(length_squared(ab), 1e-6), 0), 1)
            let d = distance_squared(p, a + ab * t)
            if d < bestDistance {
                bestDistance = d
                bestIndex = i
                bestT = t
            }
        }
        let nextDistance = bestIndex + 1 < distances.count ? distances[bestIndex + 1] : length
        let progress = simd_mix(distances[bestIndex], nextDistance, bestT)
        return (bestIndex, bestDistance.squareRoot(), progress)
    }

    /// Approximate distance from the centre line, fast enough for terrain generation.
    func roughDistance(to p: SIMD2<Float>) -> Float {
        var best = Float.greatestFiniteMagnitude
        for point in coarsePoints {
            best = min(best, distance_squared(p, point))
        }
        return best.squareRoot()
    }

    /// Terrain height: flat next to the road, rolling hills further away and
    /// a ring of mountains hiding the edge of the world.
    func terrainHeight(at p: SIMD2<Float>) -> Float {
        let roadDistance = roughDistance(to: p)
        let hillFactor = smoothstep(halfWidth + 35, halfWidth + 240, roadDistance)
        var height: Float = 0
        if hillFactor > 0 {
            let n = hillNoise.sample(p.x / 140, p.y / 140) * 0.6
                + hillNoise.sample(p.x / 55 + 17, p.y / 55 + 5) * 0.3
                + hillNoise.sample(p.x / 20 + 3, p.y / 20 + 41) * 0.1
            height = max(n - 0.25, 0) * hillHeight * 1.6 * hillFactor
        }
        let ring = smoothstep(radius + 250, radius + 750, distance(p, center))
        return height + ring * hillHeight * 3
    }

    private static func catmullRom(_ p0: SIMD2<Float>, _ p1: SIMD2<Float>, _ p2: SIMD2<Float>, _ p3: SIMD2<Float>, _ t: Float) -> SIMD2<Float> {
        let t2 = t * t
        let t3 = t2 * t
        let a = 2 * p1
        let b = (p2 - p0) * t
        let c = (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
        let d = (-p0 + 3 * p1 - 3 * p2 + p3) * t3
        return 0.5 * (a + b + c + d)
    }
}
