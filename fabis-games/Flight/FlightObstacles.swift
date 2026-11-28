//
//  FlightObstacles.swift
//  fabis-games
//
//  Hot-air balloons, flocks of birds and storm clouds in the plane's way.
//

import RealityKit
import UIKit

/// One obstacle in the scene and the parts that move.
final class ObstacleVisual {
    let kind: FlightObstacleKind
    let root: Entity
    /// Centre used for collisions; the visual bobs around it.
    let center: SIMD3<Float>
    /// Wing pivots of the birds, flapped every frame.
    let wings: [(entity: Entity, side: Float)]
    /// Lightning of a storm cloud, flickers on and off.
    let lightning: Entity?
    let phase: Float
    var isHit = false

    init(kind: FlightObstacleKind, root: Entity, center: SIMD3<Float>, wings: [(entity: Entity, side: Float)], lightning: Entity?, phase: Float) {
        self.kind = kind
        self.root = root
        self.center = center
        self.wings = wings
        self.lightning = lightning
        self.phase = phase
    }

    /// Gentle motion: balloons bob, birds flap, clouds flash.
    func animate(time: Float) {
        guard !isHit else { return }
        let t = time + phase
        switch kind {
        case .balloon:
            root.position = center + [0, sin(t * 0.6) * 1.5, 0]
            root.orientation = simd_quatf(angle: sin(t * 0.3) * 0.08, axis: [0, 0, 1])
        case .birds:
            root.position = center + [sin(t * 0.5) * 1.5, sin(t * 0.8) * 0.8, 0]
            for wing in wings {
                wing.entity.orientation = simd_quatf(angle: sin(t * 9) * 0.6 * wing.side, axis: [0, 0, 1])
            }
        case .stormCloud:
            lightning?.isEnabled = sin(t * 3.1) > 0.75 || sin(t * 7.3) > 0.93
        }
    }
}

enum ObstacleFactory {
    static func build(_ kind: FlightObstacleKind, at center: SIMD3<Float>, index: Int) -> ObstacleVisual {
        let root = Entity()
        root.position = center
        var wings: [(entity: Entity, side: Float)] = []
        var lightning: Entity?

        switch kind {
        case .balloon:
            buildBalloon(into: root, index: index)
        case .birds:
            wings = buildFlock(into: root)
        case .stormCloud:
            lightning = buildCloud(into: root)
        }
        return ObstacleVisual(kind: kind, root: root, center: center, wings: wings, lightning: lightning,
                              phase: Float(index) * 1.7)
    }

    // MARK: - Balloon

    private static let balloonColors: [(UIColor, UIColor)] = [
        (UIColor(red: 0.95, green: 0.2, blue: 0.15, alpha: 1), UIColor(red: 1, green: 0.85, blue: 0.1, alpha: 1)),
        (UIColor(red: 0.15, green: 0.45, blue: 0.95, alpha: 1), UIColor(white: 0.97, alpha: 1)),
        (UIColor(red: 0.2, green: 0.75, blue: 0.3, alpha: 1), UIColor(red: 1, green: 0.55, blue: 0.1, alpha: 1)),
        (UIColor(red: 0.6, green: 0.2, blue: 0.85, alpha: 1), UIColor(red: 0.2, green: 0.85, blue: 0.9, alpha: 1)),
    ]

    private static func buildBalloon(into root: Entity, index: Int) {
        let colors = balloonColors[index % balloonColors.count]
        // Envelope made of vertical stripes in two colours.
        var stripesA = MeshBuilder()
        var stripesB = MeshBuilder()
        let segments = 12
        let rings = 10
        let radius: Float = 4.2
        func point(_ ring: Int, _ segment: Int) -> SIMD3<Float> {
            let theta = Float(ring) / Float(rings) * .pi
            let phi = Float(segment) / Float(segments) * 2 * .pi
            // Narrower towards the bottom, like a real balloon.
            let taper: Float = theta > .pi / 2 ? 1 - (theta - .pi / 2) / (.pi / 2) * 0.55 : 1
            return SIMD3(sin(theta) * cos(phi) * taper, cos(theta) * 1.15, sin(theta) * sin(phi) * taper) * radius
        }
        for segment in 0..<segments {
            for ring in 0..<rings {
                let p0 = point(ring, segment), p1 = point(ring, segment + 1)
                let p2 = point(ring + 1, segment + 1), p3 = point(ring + 1, segment)
                var normal = normalize((p0 + p1 + p2 + p3) / 4)
                if !normal.x.isFinite { normal = [0, 1, 0] }
                if segment.isMultiple(of: 2) {
                    stripesA.addQuad(p0, p1, p2, p3, normal: normal)
                } else {
                    stripesB.addQuad(p0, p1, p2, p3, normal: normal)
                }
            }
        }
        for (builder, color) in [(stripesA, colors.0), (stripesB, colors.1)] {
            if let entity = builder.makeEntity(material: fabric(color)) {
                root.addChild(entity)
            }
        }

        // Basket hanging below on four ropes.
        let wicker = TrackFactory.colorMaterial([0.5, 0.33, 0.16], roughness: 0.95)
        let rope = TrackFactory.colorMaterial([0.2, 0.15, 0.1], roughness: 0.9)
        let basket = ModelEntity(mesh: .generateBox(size: [1.4, 1.1, 1.4], cornerRadius: 0.15), materials: [wicker])
        basket.position = [0, -7.4, 0]
        root.addChild(basket)
        for x: Float in [-0.6, 0.6] {
            for z: Float in [-0.6, 0.6] {
                let line = ModelEntity(mesh: .generateBox(size: [0.05, 3.0, 0.05]), materials: [rope])
                line.position = [x * 1.25, -5.4, z * 1.25]
                root.addChild(line)
            }
        }
    }

    private static func fabric(_ color: UIColor) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = .init(floatLiteral: 0.55)
        material.faceCulling = .none
        return material
    }

    // MARK: - Birds

    private static func buildFlock(into root: Entity) -> [(entity: Entity, side: Float)] {
        let feathers = TrackFactory.colorMaterial([0.12, 0.1, 0.1], roughness: 0.8)
        var wings: [(entity: Entity, side: Float)] = []
        // A V formation.
        let offsets: [SIMD3<Float>] = [[0, 0, 0], [-2, 0.3, -1.8], [2, -0.2, -1.8], [-4, 0.5, -3.6], [4, 0.1, -3.6], [0, 1.5, -2.5]]
        for offset in offsets {
            let bird = Entity()
            bird.position = offset
            let body = ModelEntity(mesh: .generateSphere(radius: 0.3), materials: [feathers])
            body.scale = [0.8, 0.7, 1.6]
            bird.addChild(body)
            for side: Float in [-1, 1] {
                let pivot = Entity()
                pivot.position = [side * 0.2, 0.05, 0]
                let wing = ModelEntity(mesh: .generateBox(size: [1.1, 0.05, 0.45], cornerRadius: 0.02), materials: [feathers])
                wing.position = [side * 0.55, 0, 0]
                pivot.addChild(wing)
                bird.addChild(pivot)
                wings.append((pivot, side))
            }
            root.addChild(bird)
        }
        return wings
    }

    // MARK: - Storm cloud

    private static func buildCloud(into root: Entity) -> Entity {
        var rng = SeededRandom(seed: 777)
        let vapour = TrackFactory.colorMaterial([0.42, 0.43, 0.48], roughness: 1)
        let sphere = MeshResource.generateSphere(radius: 1)
        for _ in 0..<10 {
            let puff = ModelEntity(mesh: sphere, materials: [vapour])
            puff.position = [rng.float(-5...5), rng.float(-1...2), rng.float(-3...3)]
            puff.scale = SIMD3(repeating: rng.float(2.4...4))
            root.addChild(puff)
        }

        // Zig-zag lightning bolt below the cloud.
        var glow = PhysicallyBasedMaterial()
        glow.baseColor = .init(tint: .yellow)
        glow.emissiveColor = .init(color: UIColor(red: 1, green: 0.95, blue: 0.4, alpha: 1))
        glow.emissiveIntensity = 4
        let bolt = Entity()
        var top = SIMD3<Float>(0, -2, 0)
        for step in 0..<4 {
            let bottom = top + SIMD3<Float>(step.isMultiple(of: 2) ? 1.2 : -1.2, -2.2, 0)
            let segment = ModelEntity(mesh: .generateBox(size: [0.18, distance(top, bottom), 0.18]), materials: [glow])
            segment.position = (top + bottom) / 2
            segment.orientation = simd_quatf(from: [0, 1, 0], to: normalize(top - bottom))
            bolt.addChild(segment)
            top = bottom
        }
        bolt.isEnabled = false
        root.addChild(bolt)
        return bolt
    }
}
