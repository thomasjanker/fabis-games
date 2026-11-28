//
//  TrackFactory.swift
//  fabis-games
//
//  Builds the 3D landscape of a track: terrain, road, scenery and the start gate.
//

import RealityKit
import UIKit
import simd

/// A round object the car can crash into (trees, rocks, gate posts).
struct Obstacle {
    let position: SIMD2<Float>
    let radius: Float
}

struct TrackScene {
    let root: Entity
    let obstacles: [Obstacle]
}

enum TrackFactory {
    /// Height of the road surface above the flat terrain, avoids z-fighting.
    static let roadHeight: Float = 0.06

    static func build(spec: TrackSpec, geometry: TrackGeometry) async -> TrackScene {
        let root = Entity()
        root.name = "track"
        var obstacles: [Obstacle] = []

        // Terrain and road.
        let groundMaterial = await ProceduralTextures.texturedMaterial(
            ProceduralTextures.groundImage(for: spec.theme), roughness: spec.theme.groundRoughness)
        if let terrain = makeTerrain(geometry: geometry).makeEntity(material: groundMaterial, name: "terrain") {
            root.addChild(terrain)
        }

        let roadMaterial = await ProceduralTextures.texturedMaterial(
            ProceduralTextures.roadImage(for: spec.theme), roughness: 0.9)
        if let road = makeRoad(geometry: geometry).makeEntity(material: roadMaterial, name: "road") {
            root.addChild(road)
        }

        // Course marker poles.
        let poles = makePoles(geometry: geometry)
        if let white = poles.white.makeEntity(material: colorMaterial([0.92, 0.92, 0.9], roughness: 0.5)) {
            root.addChild(white)
        }
        if let red = poles.red.makeEntity(material: colorMaterial([0.85, 0.1, 0.05], roughness: 0.4)) {
            root.addChild(red)
        }

        // Start/finish gate.
        let gate = await makeStartGate(geometry: geometry)
        root.addChild(gate.entity)
        obstacles += gate.obstacles

        // Scenery.
        let scenery = makeScenery(theme: spec.theme, geometry: geometry)
        for (builder, material) in scenery.parts {
            if let entity = builder.makeEntity(material: material) {
                root.addChild(entity)
            }
        }
        obstacles += scenery.obstacles

        return TrackScene(root: root, obstacles: obstacles)
    }

    // MARK: - Terrain

    private static func makeTerrain(geometry: TrackGeometry) -> MeshBuilder {
        let halfSize = geometry.radius + 1000
        let cells = 150
        let cellSize = halfSize * 2 / Float(cells)
        let origin = geometry.center - SIMD2<Float>(repeating: halfSize)
        let tileSize: Float = 7

        // Heights on a regular grid.
        var heights = [Float](repeating: 0, count: (cells + 1) * (cells + 1))
        for row in 0...cells {
            for column in 0...cells {
                let p = origin + SIMD2<Float>(Float(column), Float(row)) * cellSize
                heights[row * (cells + 1) + column] = geometry.terrainHeight(at: p)
            }
        }
        func height(_ column: Int, _ row: Int) -> Float {
            heights[min(max(row, 0), cells) * (cells + 1) + min(max(column, 0), cells)]
        }

        var builder = MeshBuilder()
        for row in 0...cells {
            for column in 0...cells {
                let p = origin + SIMD2<Float>(Float(column), Float(row)) * cellSize
                // Normal from central differences.
                let dx = height(column + 1, row) - height(column - 1, row)
                let dz = height(column, row + 1) - height(column, row - 1)
                let normal = normalize(SIMD3<Float>(-dx, 2 * cellSize, -dz))
                builder.addVertex([p.x, height(column, row), p.y], normal: normal, uv: p / tileSize)
            }
        }
        for row in 0..<cells {
            for column in 0..<cells {
                let i0 = UInt32(row * (cells + 1) + column)
                let i1 = i0 + 1
                let i2 = i0 + UInt32(cells + 1)
                let i3 = i2 + 1
                builder.addTriangle(i0, i1, i3, facing: [0, 1, 0])
                builder.addTriangle(i0, i3, i2, facing: [0, 1, 0])
            }
        }
        return builder
    }

    // MARK: - Road

    private static func makeRoad(geometry: TrackGeometry) -> MeshBuilder {
        var builder = MeshBuilder()
        let count = geometry.points.count
        let repeatLength = geometry.halfWidth * 2

        func edge(_ i: Int, side: Float) -> SIMD3<Float> {
            let index = i % count
            let p = geometry.points[index] + geometry.normal(at: index) * geometry.halfWidth * side
            return [p.x, roadHeight, p.y]
        }

        for i in 0..<count {
            let v0 = geometry.distances[i] / repeatLength
            let v1 = (i + 1 < count ? geometry.distances[i + 1] : geometry.length) / repeatLength
            builder.addQuad(
                edge(i, side: 1), edge(i, side: -1), edge(i + 1, side: -1), edge(i + 1, side: 1),
                normal: [0, 1, 0],
                uvs: [[0, v0], [1, v0], [1, v1], [0, v1]]
            )
        }
        return builder
    }

    /// Thin white poles with red tops along both sides of the road.
    private static func makePoles(geometry: TrackGeometry) -> (white: MeshBuilder, red: MeshBuilder) {
        var white = MeshBuilder()
        var red = MeshBuilder()
        let spacing: Float = 28
        var nextDistance: Float = spacing
        for i in geometry.points.indices where geometry.distances[i] >= nextDistance {
            nextDistance += spacing
            for side: Float in [-1, 1] {
                let p = geometry.points[i] + geometry.normal(at: i) * (geometry.halfWidth + 1.2) * side
                white.addCylinder(base: [p.x, 0, p.y], radius: 0.06, height: 0.9, segments: 6)
                red.addCylinder(base: [p.x, 0.9, p.y], radius: 0.065, height: 0.35, segments: 6)
            }
        }
        return (white, red)
    }

    // MARK: - Start gate

    private static func makeStartGate(geometry: TrackGeometry) async -> (entity: Entity, obstacles: [Obstacle]) {
        let gate = Entity()
        gate.name = "startGate"
        let start = geometry.points[0]
        let tangent = geometry.tangents[0]
        let yaw = atan2(tangent.x, tangent.y)
        gate.position = [start.x, 0, start.y]
        gate.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0])

        let checkerImage = ProceduralTextures.checkerImage()
        let checker = await ProceduralTextures.texturedMaterial(checkerImage, roughness: 0.6)

        // Checkered line on the road. Local +Z is the driving direction, +X points left.
        let w = geometry.halfWidth
        var line = MeshBuilder()
        let squares = w * 2 / 2 // 0.5 m squares, the texture holds 4 per tile
        line.addQuad([w, roadHeight + 0.01, -0.6], [-w, roadHeight + 0.01, -0.6], [-w, roadHeight + 0.01, 0.6], [w, roadHeight + 0.01, 0.6],
                     normal: [0, 1, 0], uvs: [[0, 0], [squares / 2, 0], [squares / 2, 0.3], [0, 0.3]])
        if let lineEntity = line.makeEntity(material: checker) {
            gate.addChild(lineEntity)
        }

        // Two posts and an overhead banner.
        var posts = MeshBuilder()
        let postOffset = w + 1.5
        for side: Float in [-1, 1] {
            posts.addBox(center: [postOffset * side, 2.75, 0], size: [0.4, 5.5, 0.4])
        }
        if let postEntity = posts.makeEntity(material: colorMaterial([0.15, 0.15, 0.17], roughness: 0.4, metallic: 0.8)) {
            gate.addChild(postEntity)
        }

        var banner = MeshBuilder()
        banner.addBox(center: [0, 5.0, 0], size: [postOffset * 2 + 0.4, 1.1, 0.25])
        if let bannerEntity = banner.makeEntity(material: colorMaterial([0.85, 0.08, 0.06], roughness: 0.5)) {
            gate.addChild(bannerEntity)
        }

        var stripe = MeshBuilder()
        for z: Float in [-0.13, 0.13] {
            let n: SIMD3<Float> = [0, 0, z > 0 ? 1 : -1]
            let half = postOffset * 0.8
            stripe.addQuad([-half, 4.75, z], [half, 4.75, z], [half, 5.25, z], [-half, 5.25, z],
                           normal: n, uvs: [[0, 0], [half / 2, 0], [half / 2, 0.25], [0, 0.25]])
        }
        if let stripeEntity = stripe.makeEntity(material: checker) {
            gate.addChild(stripeEntity)
        }

        let normal = geometry.normal(at: 0)
        let obstacles = [-1, 1].map { (side: Float) in
            Obstacle(position: start + normal * postOffset * side, radius: 0.5)
        }
        return (gate, obstacles)
    }

    // MARK: - Scenery

    private struct Scenery {
        var parts: [(MeshBuilder, PhysicallyBasedMaterial)] = []
        var obstacles: [Obstacle] = []
    }

    private static func makeScenery(theme: TrackTheme, geometry: TrackGeometry) -> Scenery {
        var rng = SeededRandom(seed: 2024)
        var scenery = Scenery()
        let reach = geometry.halfWidth + 40 // Further away the car can't get anyway.

        var foliage = MeshBuilder()
        var trunks = MeshBuilder()
        var snowCaps = MeshBuilder()
        var rocks = MeshBuilder()
        var cacti = MeshBuilder()
        var shrubs = MeshBuilder()

        /// Picks a spot next to the road (biased towards the edge) or anywhere in the landscape.
        func randomSpot(nearRoad: Bool, minimumGap: Float) -> SIMD2<Float>? {
            let p: SIMD2<Float>
            if nearRoad {
                let i = Int.random(in: 0..<geometry.points.count, using: &rng)
                let side: Float = Bool.random(using: &rng) ? 1 : -1
                let offset = geometry.halfWidth + minimumGap + rng.float(0...1) * rng.float(0...50)
                p = geometry.points[i] + geometry.normal(at: i) * offset * side
            } else {
                let extent = geometry.radius + 420
                p = geometry.center + SIMD2<Float>(rng.float(-extent...extent), rng.float(-extent...extent))
            }
            let d = geometry.nearest(to: p).distance
            return d >= geometry.halfWidth + minimumGap ? p : nil
        }

        func addPine(at p: SIMD2<Float>, snowy: Bool) {
            let ground = geometry.terrainHeight(at: p)
            let height = rng.float(7...15)
            let radius = height * rng.float(0.26...0.33)
            let base = SIMD3<Float>(p.x, ground, p.y)
            trunks.addCylinder(base: base - [0, 0.3, 0], radius: radius * 0.09, height: height * 0.3, segments: 6)
            // Three stacked cones form the crown.
            let layers: [(start: Float, radius: Float, height: Float)] = [(0.18, 1.0, 0.5), (0.4, 0.75, 0.42), (0.6, 0.48, 0.4)]
            let rotation = rng.float(0...6)
            for layer in layers {
                let layerBase = base + [0, height * layer.start, 0]
                foliage.addCone(base: layerBase, radius: radius * layer.radius, height: height * layer.height, rotation: rotation)
                if snowy {
                    snowCaps.addCone(base: layerBase + [0, height * layer.height * 0.45, 0],
                                     radius: radius * layer.radius * 0.58, height: height * layer.height * 0.57,
                                     rotation: rotation)
                }
            }
            if geometry.nearest(to: p).distance < reach {
                scenery.obstacles.append(Obstacle(position: p, radius: 0.7))
            }
        }

        func addRock(at p: SIMD2<Float>, scale: ClosedRange<Float>) {
            let s = rng.float(scale)
            let size = SIMD3<Float>(s * rng.float(0.8...1.4), s * rng.float(0.5...0.9), s * rng.float(0.8...1.4))
            let ground = geometry.terrainHeight(at: p)
            rocks.addRock(center: [p.x, ground + size.y * 0.25, p.y], size: size, rng: &rng)
            if s > 0.6, geometry.nearest(to: p).distance < reach {
                scenery.obstacles.append(Obstacle(position: p, radius: max(size.x, size.z) * 0.9))
            }
        }

        func addCactus(at p: SIMD2<Float>) {
            let ground = geometry.terrainHeight(at: p)
            let height = rng.float(2.5...5)
            let base = SIMD3<Float>(p.x, ground - 0.2, p.y)
            cacti.addCylinder(base: base, radius: 0.32, height: height, segments: 8)
            // Two arms bending upwards.
            for side: Float in [-1, 1] where rng.float(0...1) > 0.25 {
                let armHeight = height * rng.float(0.35...0.6)
                let angle = rng.float(0...(2 * .pi))
                let direction = SIMD3<Float>(cos(angle), 0, sin(angle)) * side
                cacti.addBox(center: base + [0, armHeight, 0] + direction * 0.55, size: [0.95, 0.42, 0.42], yaw: -angle)
                cacti.addCylinder(base: base + [0, armHeight - 0.2, 0] + direction * 0.95, radius: 0.22,
                                  height: height * rng.float(0.25...0.4), segments: 7)
            }
            if geometry.nearest(to: p).distance < reach {
                scenery.obstacles.append(Obstacle(position: p, radius: 0.6))
            }
        }

        func addShrub(at p: SIMD2<Float>) {
            let s = rng.float(0.5...1.1)
            let ground = geometry.terrainHeight(at: p)
            shrubs.addRock(center: [p.x, ground + s * 0.2, p.y], size: [s * 1.3, s * 0.7, s * 1.3], rng: &rng)
        }

        func place(_ count: Int, nearRoad: Bool, gap: Float, _ add: (SIMD2<Float>) -> Void) {
            for _ in 0..<count {
                if let p = randomSpot(nearRoad: nearRoad, minimumGap: gap) { add(p) }
            }
        }

        switch theme {
        case .forest:
            place(420, nearRoad: true, gap: 6) { addPine(at: $0, snowy: false) }
            place(520, nearRoad: false, gap: 10) { addPine(at: $0, snowy: false) }
            place(120, nearRoad: true, gap: 3) { addShrub(at: $0) }
            place(60, nearRoad: true, gap: 4) { addRock(at: $0, scale: 0.4...1.4) }
            scenery.parts = [
                (foliage, colorMaterial([0.09, 0.22, 0.10], roughness: 0.95)),
                (trunks, colorMaterial([0.30, 0.20, 0.12], roughness: 1)),
                (shrubs, colorMaterial([0.18, 0.32, 0.10], roughness: 1)),
                (rocks, colorMaterial([0.45, 0.44, 0.42], roughness: 0.9)),
            ]
        case .desert:
            place(160, nearRoad: true, gap: 5) { addCactus(at: $0) }
            place(160, nearRoad: false, gap: 8) { addCactus(at: $0) }
            place(130, nearRoad: true, gap: 4) { addRock(at: $0, scale: 0.4...2.2) }
            place(220, nearRoad: false, gap: 8) { addRock(at: $0, scale: 1...6) }
            place(200, nearRoad: true, gap: 2) { addShrub(at: $0) }
            scenery.parts = [
                (cacti, colorMaterial([0.25, 0.42, 0.20], roughness: 0.7)),
                (rocks, colorMaterial([0.62, 0.36, 0.22], roughness: 0.95)),
                (shrubs, colorMaterial([0.48, 0.42, 0.24], roughness: 1)),
            ]
        case .snow:
            place(360, nearRoad: true, gap: 6) { addPine(at: $0, snowy: true) }
            place(460, nearRoad: false, gap: 10) { addPine(at: $0, snowy: true) }
            place(90, nearRoad: true, gap: 4) { addRock(at: $0, scale: 0.5...1.8) }
            scenery.parts = [
                (foliage, colorMaterial([0.07, 0.18, 0.11], roughness: 0.95)),
                (snowCaps, colorMaterial([0.95, 0.97, 1.0], roughness: 0.55)),
                (trunks, colorMaterial([0.28, 0.20, 0.14], roughness: 1)),
                (rocks, colorMaterial([0.40, 0.41, 0.44], roughness: 0.85)),
            ]
        }
        return scenery
    }

    // MARK: - Materials

    static func colorMaterial(_ color: SIMD3<Float>, roughness: Float, metallic: Float = 0) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: UIColor(red: CGFloat(color.x), green: CGFloat(color.y), blue: CGFloat(color.z), alpha: 1))
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = .init(floatLiteral: metallic)
        return material
    }
}
