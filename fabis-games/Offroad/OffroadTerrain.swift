//
//  OffroadTerrain.swift
//  fabis-games
//
//  A summer landscape with meadows and five steep mountains. The height is an
//  analytic function, so the physics and the mesh always agree.
//

import RealityKit
import UIKit

struct OffroadTerrain {
    /// An elongated mountain: gentle along its long axis, steep across it.
    struct Mountain {
        let name: String
        let center: SIMD2<Float>
        let height: Float
        let longRadius: Float
        let shortRadius: Float
        /// Direction of the long (climbable) axis in radians.
        let angle: Float

        var axis: SIMD2<Float> { [cos(angle), sin(angle)] }
    }

    static let mountains: [Mountain] = [
        Mountain(name: "Kuhalm", center: [-150, 0], height: 38, longRadius: 95, shortRadius: 60, angle: 0.3),
        Mountain(name: "Adlerhorst", center: [170, -70], height: 62, longRadius: 115, shortRadius: 52, angle: -0.6),
        Mountain(name: "Großer Zacken", center: [30, 190], height: 100, longRadius: 150, shortRadius: 58, angle: 0.2),
        Mountain(name: "Felsnase", center: [-230, 210], height: 72, longRadius: 125, shortRadius: 48, angle: 1.1),
        Mountain(name: "Donnerkopf", center: [235, 160], height: 82, longRadius: 125, shortRadius: 52, angle: -1.2),
    ]

    /// The car can drive anywhere inside this square.
    static let limit: Float = 360
    /// Above this steepness (tan of 33°) the tyres lose their grip and the car slides.
    static let gripLimit: Float = 0.65
    static let start: SIMD2<Float> = [0, -300]

    static func height(_ x: Float, _ z: Float) -> Float {
        // Rolling meadows.
        var y = 4 * sin(x / 60) * cos(z / 75) + 2 * sin((x + z) / 37)
        for mountain in mountains {
            let dx = x - mountain.center.x, dz = z - mountain.center.y
            let u = dx * cos(mountain.angle) + dz * sin(mountain.angle)
            let v = -dx * sin(mountain.angle) + dz * cos(mountain.angle)
            y += mountain.height * exp(-(u * u / (mountain.longRadius * mountain.longRadius) + v * v / (mountain.shortRadius * mountain.shortRadius)))
        }
        // A ring of distant mountains with an uneven skyline keeps the car in.
        for (d, along) in [(abs(x), z), (abs(z), x)] where d > 340 {
            let peak = 85 + 40 * sin(along / 45) + 25 * sin(along / 19 + 1)
            y += min(0.012 * (d - 340) * (d - 340), peak)
        }
        return y
    }

    static func height(at p: SIMD2<Float>) -> Float { height(p.x, p.y) }

    /// Uphill direction; its length is the tangent of the slope angle.
    static func gradient(at p: SIMD2<Float>) -> SIMD2<Float> {
        let e: Float = 0.5
        return [(height(p.x + e, p.y) - height(p.x - e, p.y)) / (2 * e),
                (height(p.x, p.y + e) - height(p.x, p.y - e)) / (2 * e)]
    }

    static func slopeDegrees(at p: SIMD2<Float>) -> Float {
        atan(length(gradient(at: p))) * 180 / .pi
    }

    static func summit(of mountain: Mountain) -> SIMD3<Float> {
        [mountain.center.x, height(at: mountain.center), mountain.center.y]
    }

    /// Coins along the gentle axis of every mountain, leading up to the summit.
    static func coinPositions() -> [SIMD3<Float>] {
        var result: [SIMD3<Float>] = []
        for mountain in mountains {
            for side: Float in [-1, 1] {
                var t: Float = 14
                while t < mountain.longRadius * 1.5 {
                    let p = mountain.center + mountain.axis * side * t
                    if abs(p.x) < 320, abs(p.y) < 320, length(gradient(at: p)) < 0.58 {
                        result.append([p.x, height(at: p) + 1.3, p.y])
                    }
                    t += 13
                }
            }
        }
        return result
    }
}

// MARK: - Scene

struct OffroadScene {
    let root: Entity
    let obstacles: [Obstacle]
    /// Flag cloth on every summit, recoloured once it's reached.
    let flags: [ModelEntity]
}

enum OffroadSceneFactory {
    static func build() async -> OffroadScene {
        let root = Entity()
        let grass = await ProceduralTextures.texturedMaterial(ProceduralTextures.groundImage(for: .forest), roughness: 0.95)
        let rock = await ProceduralTextures.texturedMaterial(rockImage(), roughness: 0.85)

        // Terrain grid, split into grass and rock by steepness.
        let extent: Float = 480
        let spacing: Float = 4
        let count = Int(2 * extent / spacing)
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        positions.reserveCapacity((count + 1) * (count + 1))
        for row in 0...count {
            for column in 0...count {
                let x = -extent + Float(column) * spacing
                let z = -extent + Float(row) * spacing
                let g = OffroadTerrain.gradient(at: [x, z])
                positions.append([x, OffroadTerrain.height(x, z), z])
                normals.append(normalize(SIMD3(-g.x, 1, -g.y)))
            }
        }
        var grassMesh = MeshBuilder()
        var rockMesh = MeshBuilder()
        var grassIndex: [Int: UInt32] = [:]
        var rockIndex: [Int: UInt32] = [:]
        func vertex(_ i: Int, rocky: Bool) -> UInt32 {
            if rocky {
                if let index = rockIndex[i] { return index }
                let index = rockMesh.addVertex(positions[i], normal: normals[i], uv: SIMD2(positions[i].x, positions[i].z) / 6)
                rockIndex[i] = index
                return index
            }
            if let index = grassIndex[i] { return index }
            let index = grassMesh.addVertex(positions[i], normal: normals[i], uv: SIMD2(positions[i].x, positions[i].z) / 8)
            grassIndex[i] = index
            return index
        }
        let rockNormalY = 1 / (1 + OffroadTerrain.gripLimit * OffroadTerrain.gripLimit).squareRoot()
        for row in 0..<count {
            for column in 0..<count {
                let i0 = row * (count + 1) + column
                let i1 = i0 + 1, i2 = i0 + count + 1, i3 = i2 + 1
                for triangle in [[i0, i1, i3], [i0, i3, i2]] {
                    let rocky = triangle.map { normals[$0].y }.reduce(0, +) / 3 < rockNormalY
                    let a = vertex(triangle[0], rocky: rocky), b = vertex(triangle[1], rocky: rocky), c = vertex(triangle[2], rocky: rocky)
                    if rocky { rockMesh.addTriangle(a, b, c, facing: [0, 1, 0]) } else { grassMesh.addTriangle(a, b, c, facing: [0, 1, 0]) }
                }
            }
        }
        if let entity = grassMesh.makeEntity(material: grass, name: "meadows") { root.addChild(entity) }
        if let entity = rockMesh.makeEntity(material: rock, name: "rocks") { root.addChild(entity) }

        var obstacles: [Obstacle] = []
        var rng = SeededRandom(seed: 4711)
        let coins = OffroadTerrain.coinPositions().map { SIMD2($0.x, $0.z) }
        func isFree(_ p: SIMD2<Float>, gap: Float) -> Bool {
            distance(p, OffroadTerrain.start) > 25 && !coins.contains { distance_squared($0, p) < gap * gap }
                && !OffroadTerrain.mountains.contains { distance_squared($0.center, p) < 15 * 15 }
        }

        // Leafy trees in the valleys, pines on the mountain sides.
        var leaves = MeshBuilder()
        var pines = MeshBuilder()
        var trunks = MeshBuilder()
        var boulders = MeshBuilder()
        for _ in 0..<1400 {
            let p = SIMD2<Float>(rng.float(-400...400), rng.float(-400...400))
            let slope = length(OffroadTerrain.gradient(at: p))
            let ground = OffroadTerrain.height(at: p)
            guard slope < 0.55, isFree(p, gap: 9) else { continue }
            let base = SIMD3<Float>(p.x, ground - 0.3, p.y)
            if ground < 14 {
                let size = rng.float(5...9)
                trunks.addCylinder(base: base, radius: size * 0.05, height: size * 0.55, segments: 6)
                for _ in 0..<3 {
                    let offset = SIMD3<Float>(rng.float(-0.25...0.25), rng.float(0.55...0.8), rng.float(-0.25...0.25)) * size
                    leaves.addRock(center: base + offset, size: SIMD3(repeating: size * rng.float(0.28...0.38)), rng: &rng)
                }
            } else {
                let size = rng.float(7...13)
                trunks.addCylinder(base: base, radius: size * 0.035, height: size * 0.3, segments: 5)
                pines.addCone(base: base + [0, size * 0.18, 0], radius: size * 0.3, height: size * 0.5, segments: 7)
                pines.addCone(base: base + [0, size * 0.42, 0], radius: size * 0.21, height: size * 0.5, segments: 7)
            }
            if abs(p.x) < OffroadTerrain.limit, abs(p.y) < OffroadTerrain.limit {
                obstacles.append(Obstacle(position: p, radius: 0.8))
            }
        }
        // Boulders lying on the steep rock.
        for _ in 0..<500 {
            let p = SIMD2<Float>(rng.float(-400...400), rng.float(-400...400))
            guard length(OffroadTerrain.gradient(at: p)) > 0.75 else { continue }
            let s = rng.float(1...3.5)
            boulders.addRock(center: [p.x, OffroadTerrain.height(at: p), p.y], size: [s * 1.2, s * 0.8, s], rng: &rng)
        }

        // Flowers sprinkled over the meadows.
        var flowers: [MeshBuilder] = Array(repeating: MeshBuilder(), count: 4)
        var stems = MeshBuilder()
        for i in 0..<2400 {
            let p = SIMD2<Float>(rng.float(-330...330), rng.float(-330...330))
            let ground = OffroadTerrain.height(at: p)
            guard ground < 30, length(OffroadTerrain.gradient(at: p)) < 0.45 else { continue }
            let base = SIMD3<Float>(p.x, ground, p.y)
            stems.addBox(center: base + [0, 0.15, 0], size: [0.03, 0.3, 0.03])
            flowers[i % 4].addBox(center: base + [0, 0.32, 0], size: [0.16, 0.06, 0.16], yaw: rng.float(0...3))
        }

        let parts: [(MeshBuilder, SIMD3<Float>, Float)] = [
            (leaves, [0.2, 0.42, 0.12], 0.95), (pines, [0.08, 0.24, 0.12], 0.95), (trunks, [0.32, 0.22, 0.13], 1),
            (boulders, [0.5, 0.48, 0.45], 0.9), (stems, [0.2, 0.45, 0.1], 1),
            (flowers[0], [0.95, 0.15, 0.12], 0.6), (flowers[1], [1, 0.85, 0.1], 0.6),
            (flowers[2], [0.98, 0.98, 0.98], 0.6), (flowers[3], [0.6, 0.3, 0.9], 0.6),
        ]
        for (builder, color, roughness) in parts {
            if let entity = builder.makeEntity(material: TrackFactory.colorMaterial(color, roughness: roughness)) {
                root.addChild(entity)
            }
        }

        // A summit cross with a big flag on every mountain.
        var poles = MeshBuilder()
        var flagEntities: [ModelEntity] = []
        let flagMesh = MeshResource.generateBox(size: [0.15, 3, 4.5])
        for mountain in OffroadTerrain.mountains {
            let top = OffroadTerrain.summit(of: mountain)
            poles.addCylinder(base: top - [0, 0.5, 0], radius: 0.22, height: 13, segments: 8)
            poles.addBox(center: top + [0, 8, 0], size: [3.5, 0.35, 0.35])
            let flag = ModelEntity(mesh: flagMesh, materials: [RingVisual.glowing(UIColor(red: 1, green: 0.45, blue: 0, alpha: 1), intensity: 0.8)])
            flag.position = top + [0, 10.8, 2.3]
            root.addChild(flag)
            flagEntities.append(flag)
            obstacles.append(Obstacle(position: mountain.center, radius: 0.5))
        }
        if let entity = poles.makeEntity(material: TrackFactory.colorMaterial([0.45, 0.3, 0.18], roughness: 0.8)) { root.addChild(entity) }

        return OffroadScene(root: root, obstacles: obstacles, flags: flagEntities)
    }

    /// Grey mountain rock with darker cracks.
    private static func rockImage() -> CGImage? {
        let size = 256
        let noise = FractalNoise(baseSize: 4, octaves: 6, seed: 61)
        let streaks = FractalNoise(baseSize: 8, octaves: 3, seed: 62)
        var rng = SeededRandom(seed: 63)
        return ProceduralTextures.makeImage(width: size, height: size) { x, y in
            let u = Float(x) / Float(size), v = Float(y) / Float(size)
            let n = noise.sample(u, v)
            let crack = smoothstep(0.48, 0.5, streaks.sample(u, v)) * smoothstep(0.52, 0.5, streaks.sample(u, v))
            var color = SIMD3<Float>(0.52, 0.5, 0.47) * (0.65 + 0.6 * n)
            color *= 1 - crack * 0.22
            color *= 0.92 + 0.16 * rng.float(0...1)
            return color
        }
    }
}
