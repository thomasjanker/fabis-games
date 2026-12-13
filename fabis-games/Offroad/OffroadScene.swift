//
//  OffroadScene.swift
//  fabis-games
//
//  Builds the 3D landscape for an off-road land: ground split into meadow or
//  sand, drivable stone and dark cliffs, plus water, decoration and goal flags.
//

import RealityKit
import UIKit

struct OffroadScene {
    let root: Entity
    let obstacles: [Obstacle]
    /// Flag cloth on every goal, recoloured once it's reached.
    let flags: [ModelEntity]
}

enum OffroadSceneFactory {
    static let flagColor = UIColor(red: 1, green: 0.45, blue: 0, alpha: 1)
    static let reachedColor = UIColor(red: 0.2, green: 0.9, blue: 0.2, alpha: 1)

    /// Above this steepness the ground is drawn as stone, above `cliffSlope` as a dark cliff.
    private static func stoneSlope(for land: OffroadLand) -> Float { land == .canyon ? 0.35 : 0.5 }
    private static let cliffSlope: Float = 1.3

    static func build(terrain: OffroadTerrain) async -> OffroadScene {
        let land = terrain.land
        let root = Entity()

        // Ground materials.
        let grass = await ProceduralTextures.texturedMaterial(ProceduralTextures.groundImage(for: .forest), roughness: 0.95)
        var sand = await ProceduralTextures.texturedMaterial(ProceduralTextures.groundImage(for: .desert), roughness: 0.95)
        let stoneColor: SIMD3<Float> = switch land {
        case .mountains: [0.55, 0.53, 0.5]
        case .beach: [0.72, 0.64, 0.52]
        case .canyon: [0.78, 0.4, 0.22]
        }
        let stone = await ProceduralTextures.texturedMaterial(rockImage(color: stoneColor, strata: land == .canyon), roughness: 0.85)
        let cliff = await ProceduralTextures.texturedMaterial(rockImage(color: stoneColor * 0.62, strata: true), roughness: 0.9)
        if land == .canyon {
            sand.baseColor.tint = UIColor(red: 1, green: 0.72, blue: 0.55, alpha: 1)
        }

        // Terrain grid, every triangle sorted into one of four meshes.
        let extent: Float = 420
        let spacing: Float = 3
        let count = Int(2 * extent / spacing)
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        positions.reserveCapacity((count + 1) * (count + 1))
        normals.reserveCapacity((count + 1) * (count + 1))
        for row in 0...count {
            for column in 0...count {
                let x = -extent + Float(column) * spacing
                let z = -extent + Float(row) * spacing
                let g = terrain.gradient(at: [x, z])
                positions.append([x, terrain.height(x, z), z])
                normals.append(normalize(SIMD3(-g.x, 1, -g.y)))
            }
        }
        var meshes = Array(repeating: MeshBuilder(), count: 4) // grass, sand, stone, cliff
        var indexMaps = Array(repeating: [Int: UInt32](), count: 4)
        let uvScale: [Float] = [8, 8, 6, 6]
        let stoneY = 1 / (1 + stoneSlope(for: land) * stoneSlope(for: land)).squareRoot()
        let cliffY = 1 / (1 + cliffSlope * cliffSlope).squareRoot()
        for row in 0..<count {
            for column in 0..<count {
                let i0 = row * (count + 1) + column
                let i1 = i0 + 1, i2 = i0 + count + 1, i3 = i2 + 1
                for triangle in [(i0, i1, i3), (i0, i3, i2)] {
                    let corners = [triangle.0, triangle.1, triangle.2]
                    let normalY = corners.map { normals[$0].y }.reduce(0, +) / 3
                    let heightAverage = corners.map { positions[$0].y }.reduce(0, +) / 3
                    let kind: Int
                    if normalY < cliffY {
                        kind = 3
                    } else if normalY < stoneY {
                        kind = 2
                    } else {
                        kind = switch land {
                        case .mountains: 0
                        case .canyon: 1
                        case .beach: heightAverage < 6.5 ? 1 : 0
                        }
                    }
                    let indices = corners.map { i -> UInt32 in
                        if let index = indexMaps[kind][i] { return index }
                        let index = meshes[kind].addVertex(positions[i], normal: normals[i],
                                                           uv: (kind == 3 ? SIMD2((positions[i].x + positions[i].z) * 0.7, -positions[i].y)
                                                                          : SIMD2(positions[i].x, positions[i].z)) / uvScale[kind])
                        indexMaps[kind][i] = index
                        return index
                    }
                    meshes[kind].addTriangle(indices[0], indices[1], indices[2], facing: [0, 1, 0])
                }
            }
        }
        for (builder, material) in zip(meshes, [grass, sand, stone, cliff]) {
            if let entity = builder.makeEntity(material: material, name: "ground") { root.addChild(entity) }
        }

        if let waterLevel = terrain.waterLevel {
            root.addChild(makeSea(level: waterLevel))
        }

        var obstacles: [Obstacle] = []
        var rng = SeededRandom(seed: 4711)
        let coins = terrain.coinPositions().map { SIMD2($0.x, $0.z) }
        func isFree(_ p: SIMD2<Float>, gap: Float) -> Bool {
            distance(p, terrain.start) > 25 && !coins.contains { distance_squared($0, p) < gap * gap }
                && !terrain.goals.contains { distance_squared($0.position, p) < 15 * 15 }
        }

        // Boulders lying on the stone, flowers on the meadows.
        var boulders = MeshBuilder()
        for _ in 0..<700 {
            let p = SIMD2<Float>(rng.float(-410...410), rng.float(-410...410))
            let slope = length(terrain.gradient(at: p))
            guard slope > stoneSlope(for: land), slope < 1.3, !terrain.isUnderwater(p), isFree(p, gap: 8) else { continue }
            let s = rng.float(0.5...1.6)
            boulders.addRock(center: [p.x, terrain.height(at: p), p.y], size: [s * 1.2, s * 0.8, s], rng: &rng)
        }
        var flowers: [MeshBuilder] = Array(repeating: MeshBuilder(), count: 4)
        var stems = MeshBuilder()
        if land != .canyon {
            for i in 0..<2600 {
                let p = SIMD2<Float>(rng.float(-330...330), rng.float(-330...330))
                let ground = terrain.height(at: p)
                guard length(terrain.gradient(at: p)) < 0.4, land == .mountains ? ground < 60 : ground > 7 else { continue }
                let base = SIMD3<Float>(p.x, ground, p.y)
                stems.addBox(center: base + [0, 0.15, 0], size: [0.03, 0.3, 0.03])
                flowers[i % 4].addBox(center: base + [0, 0.32, 0], size: [0.16, 0.06, 0.16], yaw: rng.float(0...3))
            }
        }
        let parts: [(MeshBuilder, SIMD3<Float>, Float)] = [
            (boulders, stoneColor * 0.85, 0.9), (stems, [0.2, 0.45, 0.1], 1),
            (flowers[0], [0.95, 0.15, 0.12], 0.6), (flowers[1], [1, 0.85, 0.1], 0.6),
            (flowers[2], [0.98, 0.98, 0.98], 0.6), (flowers[3], [0.6, 0.3, 0.9], 0.6),
        ]
        for (builder, color, roughness) in parts {
            if let entity = builder.makeEntity(material: TrackFactory.colorMaterial(color, roughness: roughness)) {
                root.addChild(entity)
            }
        }

        if land == .beach {
            obstacles += addBeachDecoration(to: root, terrain: terrain, rng: &rng)
        }

        // A flag on every goal; on the beach a treasure chest stands below it.
        var poles = MeshBuilder()
        var chests = MeshBuilder()
        var lids = MeshBuilder()
        var flagEntities: [ModelEntity] = []
        let flagMesh = MeshResource.generateBox(size: [0.15, 3, 4.5])
        for goal in terrain.goals {
            let top = SIMD3<Float>(goal.position.x, terrain.height(at: goal.position), goal.position.y)
            poles.addCylinder(base: top - [0, 0.5, 0], radius: 0.22, height: 13, segments: 8)
            let flag = ModelEntity(mesh: flagMesh, materials: [RingVisual.glowing(flagColor, intensity: 0.8)])
            flag.position = top + [0, 10.8, 2.3]
            root.addChild(flag)
            flagEntities.append(flag)
            obstacles.append(Obstacle(position: goal.position, radius: 0.5))
            if land == .beach {
                chests.addBox(center: top + [1.6, 0.4, 0], size: [1.4, 0.8, 0.9])
                lids.addBox(center: top + [1.6, 0.9, 0], size: [1.45, 0.25, 0.95])
            }
        }
        if let entity = poles.makeEntity(material: TrackFactory.colorMaterial([0.45, 0.3, 0.18], roughness: 0.8)) { root.addChild(entity) }
        if let entity = chests.makeEntity(material: TrackFactory.colorMaterial([0.45, 0.25, 0.1], roughness: 0.8)) { root.addChild(entity) }
        if let entity = lids.makeEntity(material: TrackFactory.colorMaterial([1, 0.78, 0.2], roughness: 0.3, metallic: 1)) { root.addChild(entity) }

        return OffroadScene(root: root, obstacles: obstacles, flags: flagEntities)
    }

    // MARK: - Parachute

    /// A red-and-white striped canopy with cords down to the car roof.
    /// The car hangs below it; `roofHeight` is where the cords meet the car.
    static func makeParachute(roofHeight: Float) -> Entity {
        let root = Entity()
        let radius: Float = 3.6
        let height: Float = 1.9
        let base = roofHeight + 4.2
        let segments = 14
        let rings = 5
        var stripes = [MeshBuilder(), MeshBuilder()]
        func point(_ ring: Int, _ segment: Int) -> SIMD3<Float> {
            let theta = Float(ring) / Float(rings) * .pi / 2
            let phi = Float(segment) / Float(segments) * 2 * .pi
            return [cos(phi) * sin(theta) * radius, base + cos(theta) * height, sin(phi) * sin(theta) * radius]
        }
        for ring in 0..<rings {
            for segment in 0..<segments {
                let p0 = point(ring, segment), p1 = point(ring, segment + 1)
                let p2 = point(ring + 1, segment + 1), p3 = point(ring + 1, segment)
                let mid = (p0 + p1 + p2 + p3) / 4
                let outward = normalize(mid - [0, base, 0])
                // Both sides, so it also looks right from below.
                stripes[segment % 2].addQuad(p0, p1, p2, p3, normal: outward)
                stripes[segment % 2].addQuad(p3, p2, p1, p0, normal: -outward)
            }
        }
        for (builder, color) in zip(stripes, [UIColor(red: 0.9, green: 0.1, blue: 0.1, alpha: 1), UIColor(white: 0.97, alpha: 1)]) {
            var material = PhysicallyBasedMaterial()
            material.baseColor = .init(tint: color)
            material.roughness = .init(floatLiteral: 0.6)
            if let entity = builder.makeEntity(material: material, name: "canopy") { root.addChild(entity) }
        }
        // Cords from the rim to the roof.
        let cord = TrackFactory.colorMaterial([0.15, 0.15, 0.15], roughness: 0.8)
        let anchor = SIMD3<Float>(0, roofHeight, 0)
        for i in 0..<8 {
            let phi = Float(i) / 8 * 2 * .pi
            let rim = SIMD3<Float>(cos(phi) * radius * 0.97, base + 0.05, sin(phi) * radius * 0.97)
            let along = rim - anchor
            let line = ModelEntity(mesh: .generateCylinder(height: length(along), radius: 0.025), materials: [cord])
            line.position = (rim + anchor) / 2
            line.orientation = simd_quatf(from: [0, 1, 0], to: normalize(along))
            root.addChild(line)
        }
        return root
    }

    // MARK: - Beach

    /// Shiny sea all around the island with a sandy floor beneath it.
    private static func makeSea(level: Float) -> Entity {
        let sea = Entity()
        var water = PhysicallyBasedMaterial()
        water.baseColor = .init(tint: UIColor(red: 0.05, green: 0.42, blue: 0.55, alpha: 1))
        water.roughness = .init(floatLiteral: 0.08)
        water.metallic = .init(floatLiteral: 0.1)
        water.clearcoat = .init(floatLiteral: 1)
        water.blending = .transparent(opacity: .init(floatLiteral: 0.82))
        let surface = ModelEntity(mesh: .generatePlane(width: 3000, depth: 3000), materials: [water])
        surface.position = [0, level, 0]
        sea.addChild(surface)
        let floor = ModelEntity(mesh: .generatePlane(width: 3000, depth: 3000),
                                materials: [TrackFactory.colorMaterial([0.55, 0.5, 0.38], roughness: 1)])
        floor.position = [0, level - 5.2, 0]
        sea.addChild(floor)
        return sea
    }

    /// A lighthouse next to its goal and colourful sunshades near the start.
    private static func addBeachDecoration(to root: Entity, terrain: OffroadTerrain, rng: inout SeededRandom) -> [Obstacle] {
        var obstacles: [Obstacle] = []
        var red = MeshBuilder()
        var white = MeshBuilder()
        if let goal = terrain.goals.first {
            let spot = goal.position + [9, 4]
            let ground = terrain.height(at: spot)
            for ring in 0..<6 {
                let radius = 2.6 - Float(ring) * 0.22
                let base = SIMD3<Float>(spot.x, ground - 0.5 + Float(ring) * 2.6, spot.y)
                if ring.isMultiple(of: 2) {
                    red.addCylinder(base: base, radius: radius, height: 2.6, segments: 14)
                } else {
                    white.addCylinder(base: base, radius: radius, height: 2.6, segments: 14)
                }
            }
            red.addCone(base: [spot.x, ground + 17.8, spot.y], radius: 2.2, height: 2.4, segments: 14)
            let lamp = ModelEntity(mesh: .generateCylinder(height: 1.6, radius: 1.3), materials: [RingVisual.glowing(.yellow, intensity: 1.5)])
            lamp.position = [spot.x, ground + 17, spot.y]
            root.addChild(lamp)
            obstacles.append(Obstacle(position: spot, radius: 2.8))
        }
        // Sunshades on the beach near the start.
        var poles = MeshBuilder()
        var shades = [MeshBuilder(), MeshBuilder()]
        for i in 0..<8 {
            let p = terrain.start + [Float(i - 4) * 11 + rng.float(-2...2), -18 + rng.float(-4...4)]
            guard !terrain.isUnderwater(p) else { continue }
            let ground = terrain.height(at: p)
            poles.addCylinder(base: [p.x, ground - 0.2, p.y], radius: 0.06, height: 2.6, segments: 6)
            shades[i % 2].addCone(base: [p.x, ground + 2.1, p.y], radius: 1.6, height: 0.6, segments: 12)
            obstacles.append(Obstacle(position: p, radius: 0.4))
        }
        let parts: [(MeshBuilder, SIMD3<Float>)] = [(red, [0.85, 0.1, 0.1]), (white, [0.97, 0.97, 0.97]), (poles, [0.9, 0.9, 0.9]),
                                                     (shades[0], [0.1, 0.45, 0.95]), (shades[1], [1, 0.8, 0.1])]
        for (builder, color) in parts {
            if let entity = builder.makeEntity(material: TrackFactory.colorMaterial(color, roughness: 0.6)) { root.addChild(entity) }
        }
        return obstacles
    }

    // MARK: - Textures

    /// Rock with noise and fine cracks; `strata` adds horizontal layers like in a canyon wall.
    private static func rockImage(color: SIMD3<Float>, strata: Bool) -> CGImage? {
        let size = 256
        let noise = FractalNoise(baseSize: 4, octaves: 6, seed: 61)
        let streaks = FractalNoise(baseSize: 8, octaves: 3, seed: 62)
        var rng = SeededRandom(seed: 63)
        return ProceduralTextures.makeImage(width: size, height: size) { x, y in
            let u = Float(x) / Float(size), v = Float(y) / Float(size)
            let n = noise.sample(u, v)
            let crack = smoothstep(0.48, 0.5, streaks.sample(u, v)) * smoothstep(0.52, 0.5, streaks.sample(u, v))
            var c = color * (0.7 + 0.5 * n)
            if strata {
                c *= 0.9 + 0.12 * sin((v + n * 0.08) * 2 * .pi * 6)
            }
            c *= 1 - crack * 0.22
            c *= 0.93 + 0.14 * rng.float(0...1)
            return c
        }
    }
}
