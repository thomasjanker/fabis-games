//
//  FlightSceneFactory.swift
//  fabis-games
//
//  Builds the landscape, the rings and the guide trail of an air course.
//

import RealityKit
import UIKit

/// One ring in the scene; its colour shows whether it is next, passed or missed.
final class RingVisual {
    enum State {
        case waiting
        case next
        case passed
        case missed
    }

    let model: ModelEntity
    let stunt: StuntKind?
    let isFinish: Bool
    private(set) var state: State = .waiting

    init(model: ModelEntity, stunt: StuntKind?, isFinish: Bool) {
        self.model = model
        self.stunt = stunt
        self.isFinish = isFinish
    }

    func set(_ state: State) {
        self.state = state
        model.model?.materials = [material(for: state)]
    }

    private func material(for state: State) -> PhysicallyBasedMaterial {
        let base: UIColor = if let stunt { stunt.color } else if isFinish { UIColor(red: 0.95, green: 0.15, blue: 0.1, alpha: 1) } else { .orange }
        switch state {
        case .waiting: return Self.glowing(base, intensity: 0.5)
        case .next: return Self.glowing(isFinish || stunt != nil ? base : .yellow, intensity: 2.2)
        case .passed: return Self.glowing(UIColor(red: 0.2, green: 0.9, blue: 0.3, alpha: 1), intensity: 0.8)
        case .missed: return Self.glowing(UIColor(white: 0.5, alpha: 1), intensity: 0.1)
        }
    }

    static func glowing(_ color: UIColor, intensity: Float) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.emissiveColor = .init(color: color)
        material.emissiveIntensity = intensity
        material.roughness = .init(floatLiteral: 0.3)
        material.metallic = .init(floatLiteral: 0.2)
        return material
    }
}

struct FlightScene {
    let root: Entity
    let rings: [RingVisual]
    /// One entity per coin, in the same order as `FlightCourseGeometry.coins`.
    let coins: [Entity]
    let obstacles: [ObstacleVisual]
}

enum FlightSceneFactory {
    static func build(spec: FlightCourseSpec, geometry: FlightCourseGeometry, withObstacles: Bool) async -> FlightScene {
        let obstacleSpots = withObstacles ? geometry.obstacles : []
        let root = Entity()
        root.name = "course"

        let ground = await ProceduralTextures.texturedMaterial(
            ProceduralTextures.groundImage(for: spec.theme), roughness: spec.theme.groundRoughness)
        if let terrain = makeTerrain(geometry: geometry).makeEntity(material: ground, name: "terrain") {
            root.addChild(terrain)
        }
        for (builder, material) in makeScenery(theme: spec.theme, geometry: geometry) {
            if let entity = builder.makeEntity(material: material) {
                root.addChild(entity)
            }
        }

        // Guide trail of small glowing diamonds along the ideal line.
        var trail = MeshBuilder()
        var d: Float = 20
        while d < geometry.length {
            let point = geometry.point(atDistance: d)
            // Leave a gap at every obstacle so it's clear the line can't be followed there.
            let blocked = obstacleSpots.contains { distance($0.position, point) < $0.kind.radius + 8 }
            if !blocked {
                trail.addBox(center: point, size: [0.35, 0.35, 0.35], yaw: .pi / 4)
            }
            d += 7
        }
        if let trailEntity = trail.makeEntity(material: RingVisual.glowing(UIColor(red: 0.7, green: 0.9, blue: 1, alpha: 1), intensity: 1.2)) {
            root.addChild(trailEntity)
        }

        // Rings.
        var ringMesh = MeshBuilder()
        ringMesh.addTorus(center: .zero, radius: FlightCourseGeometry.ringRadius, tube: 0.45)
        let mesh = try? ringMesh.makeMesh(name: "ring")
        var rings: [RingVisual] = []
        for (index, ring) in geometry.rings.enumerated() {
            guard let mesh else { break }
            let holder = Entity()
            // Local -Z points along the flight direction, so text on +Z faces the approaching plane.
            holder.look(at: ring.center + ring.normal, from: ring.center, relativeTo: nil)
            let model = ModelEntity(mesh: mesh, materials: [])
            holder.addChild(model)
            let isFinish = index == geometry.rings.count - 1
            let visual = RingVisual(model: model, stunt: ring.stunt, isFinish: isFinish)
            visual.set(.waiting)

            if let stunt = ring.stunt {
                holder.addChild(label(stunt.title.uppercased(), color: stunt.color, height: FlightCourseGeometry.ringRadius + 2.2))
            } else if isFinish {
                holder.addChild(label("ZIEL", color: .white, height: FlightCourseGeometry.ringRadius + 2.2))
            }
            root.addChild(holder)
            rings.append(visual)
        }
        // Big golden coins floating along the course.
        var gold = PhysicallyBasedMaterial()
        gold.baseColor = .init(tint: UIColor(red: 1.0, green: 0.78, blue: 0.18, alpha: 1))
        gold.metallic = .init(floatLiteral: 1)
        gold.roughness = .init(floatLiteral: 0.25)
        gold.emissiveColor = .init(color: UIColor(red: 1.0, green: 0.7, blue: 0.1, alpha: 1))
        gold.emissiveIntensity = 0.5
        let coinModel = ModelEntity(mesh: .generateCylinder(height: 0.25, radius: 1.1), materials: [gold])
        coinModel.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        var coins: [Entity] = []
        for position in geometry.coins {
            let coin = Entity()
            coin.position = position
            coin.addChild(coinModel.clone(recursive: true))
            root.addChild(coin)
            coins.append(coin)
        }

        // Obstacles on the ideal line.
        var obstacles: [ObstacleVisual] = []
        for (index, obstacle) in obstacleSpots.enumerated() {
            let visual = ObstacleFactory.build(obstacle.kind, at: obstacle.position, index: index)
            if obstacle.kind == .birds {
                // The flock flies towards the plane.
                let i = geometry.nearest(to: obstacle.position).index
                visual.root.look(at: obstacle.position + geometry.tangents[i], from: obstacle.position, relativeTo: nil)
            }
            root.addChild(visual.root)
            obstacles.append(visual)
        }

        return FlightScene(root: root, rings: rings, coins: coins, obstacles: obstacles)
    }

    private static func label(_ text: String, color: UIColor, height: Float) -> Entity {
        let mesh = MeshResource.generateText(text, extrusionDepth: 0.2, font: .systemFont(ofSize: 2.2, weight: .black),
                                             containerFrame: .zero, alignment: .center, lineBreakMode: .byClipping)
        let entity = ModelEntity(mesh: mesh, materials: [RingVisual.glowing(color, intensity: 1.5)])
        entity.position = [-mesh.bounds.center.x, height, 0]
        return entity
    }

    // MARK: - Landscape

    private static func makeTerrain(geometry: FlightCourseGeometry) -> MeshBuilder {
        let halfSize = geometry.radius + 1200
        let cells = 140
        let cellSize = halfSize * 2 / Float(cells)
        let origin = geometry.center - SIMD2<Float>(repeating: halfSize)
        let tileSize: Float = 10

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

    private static func makeScenery(theme: TrackTheme, geometry: FlightCourseGeometry) -> [(MeshBuilder, PhysicallyBasedMaterial)] {
        var rng = SeededRandom(seed: 4242)
        var foliage = MeshBuilder()
        var trunks = MeshBuilder()
        var snowCaps = MeshBuilder()
        var rocks = MeshBuilder()
        let extent = geometry.radius + 500

        func randomSpot() -> SIMD2<Float> {
            geometry.center + SIMD2<Float>(rng.float(-extent...extent), rng.float(-extent...extent))
        }

        func addPine(at p: SIMD2<Float>, snowy: Bool) {
            let ground = geometry.terrainHeight(at: p)
            let height = rng.float(9...18)
            let radius = height * rng.float(0.26...0.32)
            let base = SIMD3<Float>(p.x, ground, p.y)
            trunks.addCylinder(base: base - [0, 0.3, 0], radius: radius * 0.09, height: height * 0.3, segments: 5)
            for layer: (start: Float, radius: Float, height: Float) in [(0.18, 1.0, 0.5), (0.42, 0.7, 0.45)] {
                let layerBase = base + [0, height * layer.start, 0]
                foliage.addCone(base: layerBase, radius: radius * layer.radius, height: height * layer.height, segments: 7)
                if snowy {
                    snowCaps.addCone(base: layerBase + [0, height * layer.height * 0.45, 0],
                                     radius: radius * layer.radius * 0.58, height: height * layer.height * 0.57, segments: 7)
                }
            }
        }

        func addRock(at p: SIMD2<Float>, scale: ClosedRange<Float>) {
            let s = rng.float(scale)
            let size = SIMD3<Float>(s * rng.float(0.8...1.4), s * rng.float(0.5...1.1), s * rng.float(0.8...1.4))
            rocks.addRock(center: [p.x, geometry.terrainHeight(at: p) + size.y * 0.2, p.y], size: size, rng: &rng)
        }

        switch theme {
        case .forest:
            for _ in 0..<1600 { addPine(at: randomSpot(), snowy: false) }
            for _ in 0..<120 { addRock(at: randomSpot(), scale: 1...4) }
            return [
                (foliage, TrackFactory.colorMaterial([0.09, 0.22, 0.10], roughness: 0.95)),
                (trunks, TrackFactory.colorMaterial([0.30, 0.20, 0.12], roughness: 1)),
                (rocks, TrackFactory.colorMaterial([0.45, 0.44, 0.42], roughness: 0.9)),
            ]
        case .desert:
            for _ in 0..<500 { addRock(at: randomSpot(), scale: 2...12) }
            return [(rocks, TrackFactory.colorMaterial([0.62, 0.36, 0.22], roughness: 0.95))]
        case .snow:
            for _ in 0..<1200 { addPine(at: randomSpot(), snowy: true) }
            for _ in 0..<200 { addRock(at: randomSpot(), scale: 2...8) }
            return [
                (foliage, TrackFactory.colorMaterial([0.07, 0.18, 0.11], roughness: 0.95)),
                (snowCaps, TrackFactory.colorMaterial([0.95, 0.97, 1.0], roughness: 0.55)),
                (trunks, TrackFactory.colorMaterial([0.28, 0.20, 0.14], roughness: 1)),
                (rocks, TrackFactory.colorMaterial([0.40, 0.41, 0.44], roughness: 0.85)),
            ]
        }
    }
}
