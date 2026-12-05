//
//  SnowboarderFactory.swift
//  fabis-games
//
//  Builds a snowboarder on a board. The board points along +Z.
//

import RealityKit
import UIKit

final class SnowboarderRig {
    let root: Entity
    /// Tilted for leaning into turns and for the slope.
    let board: Entity
    /// The rider above the board, crouches and raises the arms in the air.
    let rider: Entity
    let arms: [Entity]
    /// Snow spray behind the board.
    let spray: Entity?
    /// Flame of the bought rocket backpack, shown while the rocket burns.
    let rocketFlame: Entity?

    init(root: Entity, board: Entity, rider: Entity, arms: [Entity], spray: Entity?, rocketFlame: Entity? = nil) {
        self.rocketFlame = rocketFlame
        self.root = root
        self.board = board
        self.rider = rider
        self.arms = arms
        self.spray = spray
    }
}

enum SnowboarderFactory {
    static func build(withSpray: Bool = false, withRocket: Bool = false) -> SnowboarderRig {
        let jacket = TrackFactory.colorMaterial([0.95, 0.35, 0.05], roughness: 0.6)
        let pants = TrackFactory.colorMaterial([0.1, 0.25, 0.55], roughness: 0.8)
        let dark = TrackFactory.colorMaterial([0.08, 0.08, 0.1], roughness: 0.5)
        let skin = TrackFactory.colorMaterial([0.95, 0.75, 0.6], roughness: 0.7)
        var helmet = PhysicallyBasedMaterial()
        helmet.baseColor = .init(tint: UIColor(red: 0.95, green: 0.9, blue: 0.1, alpha: 1))
        helmet.roughness = .init(floatLiteral: 0.25)
        helmet.clearcoat = .init(floatLiteral: 1)
        var goggles = PhysicallyBasedMaterial()
        goggles.baseColor = .init(tint: UIColor(red: 0.2, green: 0.6, blue: 1, alpha: 1))
        goggles.metallic = .init(floatLiteral: 1)
        goggles.roughness = .init(floatLiteral: 0.05)
        var deck = PhysicallyBasedMaterial()
        deck.baseColor = .init(tint: UIColor(red: 0.1, green: 0.8, blue: 0.6, alpha: 1))
        deck.roughness = .init(floatLiteral: 0.3)
        deck.clearcoat = .init(floatLiteral: 1)

        let root = Entity()
        let board = Entity()
        root.addChild(board)
        board.addChild(box([0.32, 0.04, 1.6], corner: 0.015, deck, at: [0, 0.03, 0]))
        board.addChild(box([0.3, 0.02, 0.5], corner: 0.01, dark, at: [0, 0.06, 0.55]))
        board.addChild(box([0.3, 0.02, 0.5], corner: 0.01, dark, at: [0, 0.06, -0.55]))

        // The rider stands sideways on the board, facing +X and turned a little towards the front.
        let rider = Entity()
        rider.orientation = simd_quatf(angle: -0.25, axis: [0, 1, 0])
        board.addChild(rider)
        for z: Float in [-0.22, 0.22] {
            // Bent legs (two segments each).
            rider.addChild(box([0.14, 0.45, 0.14], corner: 0.05, pants, at: [0.05, 0.3, z]))
            rider.addChild(box([0.15, 0.42, 0.15], corner: 0.05, pants, at: [-0.02, 0.7, z * 0.8]))
            rider.addChild(box([0.2, 0.1, 0.13], corner: 0.04, dark, at: [0.04, 0.1, z]))
        }
        rider.addChild(box([0.32, 0.55, 0.42], corner: 0.12, jacket, at: [0, 1.15, 0]))
        let head = ModelEntity(mesh: .generateSphere(radius: 0.15), materials: [helmet])
        head.position = [0.02, 1.58, 0]
        rider.addChild(head)
        rider.addChild(box([0.08, 0.08, 0.22], corner: 0.03, goggles, at: [0.14, 1.57, 0]))
        rider.addChild(box([0.05, 0.08, 0.14], corner: 0.02, skin, at: [0.15, 1.47, 0]))

        // Arms stretched out for balance.
        var arms: [Entity] = []
        for side: Float in [-1, 1] {
            let shoulder = Entity()
            shoulder.position = [0, 1.35, side * 0.24]
            shoulder.addChild(box([0.11, 0.11, 0.5], corner: 0.04, jacket, at: [0, 0, side * 0.25]))
            shoulder.addChild(box([0.12, 0.12, 0.12], corner: 0.05, dark, at: [0, 0, side * 0.52]))
            shoulder.orientation = simd_quatf(angle: side * 0.3, axis: [1, 0, 0])
            rider.addChild(shoulder)
            arms.append(shoulder)
        }

        var spray: Entity?
        if withSpray {
            let emitter = Entity()
            emitter.position = [0, 0.05, -0.7]
            var particles = ParticleEmitterComponent()
            particles.emitterShape = .box
            particles.emitterShapeSize = [0.4, 0.05, 0.3]
            particles.birthLocation = .volume
            particles.birthDirection = .local
            particles.emissionDirection = [0, 0.6, -1]
            particles.speed = 2
            particles.speedVariation = 1
            particles.particlesInheritTransform = false
            particles.mainEmitter.birthRate = 0
            particles.mainEmitter.lifeSpan = 0.9
            particles.mainEmitter.size = 0.12
            particles.mainEmitter.sizeMultiplierAtEndOfLifespan = 3
            particles.mainEmitter.acceleration = [0, -4, 0]
            particles.mainEmitter.opacityCurve = .gradualFadeInOut
            particles.mainEmitter.color = .evolving(start: .single(UIColor(white: 1, alpha: 0.9)), end: .single(UIColor(white: 1, alpha: 0)))
            emitter.components.set(particles)
            board.addChild(emitter)
            spray = emitter
        }
        let flame = withRocket ? addRocket(to: rider) : nil
        return SnowboarderRig(root: root, board: board, rider: rider, arms: arms, spray: spray, rocketFlame: flame)
    }

    /// A red rocket strapped to the rider's back (the back is −X). Returns the hidden flame.
    private static func addRocket(to rider: Entity) -> Entity {
        var red = PhysicallyBasedMaterial()
        red.baseColor = .init(tint: UIColor(red: 0.9, green: 0.1, blue: 0.08, alpha: 1))
        red.roughness = .init(floatLiteral: 0.3)
        red.clearcoat = .init(floatLiteral: 1)
        let white = TrackFactory.colorMaterial([0.95, 0.95, 0.95], roughness: 0.4)
        let metal = TrackFactory.colorMaterial([0.6, 0.62, 0.66], roughness: 0.2, metallic: 1)

        let rocket = Entity()
        rocket.position = [-0.27, 1.15, 0]
        rocket.addChild(ModelEntity(mesh: .generateCylinder(height: 0.7, radius: 0.11), materials: [red]))
        let tip = ModelEntity(mesh: .generateCone(height: 0.22, radius: 0.11), materials: [white])
        tip.position = [0, 0.46, 0]
        rocket.addChild(tip)
        let nozzle = ModelEntity(mesh: .generateCylinder(height: 0.1, radius: 0.08), materials: [metal])
        nozzle.position = [0, -0.4, 0]
        rocket.addChild(nozzle)
        for angle: Float in [0, .pi / 2, .pi, .pi * 1.5] {
            let fin = ModelEntity(mesh: .generateBox(size: [0.02, 0.18, 0.12]), materials: [white])
            fin.position = simd_quatf(angle: angle, axis: [0, 1, 0]).act([0, -0.28, 0.12])
            fin.orientation = simd_quatf(angle: angle, axis: [0, 1, 0])
            rocket.addChild(fin)
        }
        rocket.addChild(ModelEntity(mesh: .generateBox(size: [0.04, 0.05, 0.4]), materials: [metal]))

        // Flame pointing down out of the nozzle.
        var fire = PhysicallyBasedMaterial()
        fire.baseColor = .init(tint: UIColor(red: 1, green: 0.6, blue: 0.1, alpha: 1))
        fire.emissiveColor = .init(color: UIColor(red: 1, green: 0.5, blue: 0.05, alpha: 1))
        fire.emissiveIntensity = 6
        let flame = Entity()
        flame.position = [0, -0.45, 0]
        let cone = ModelEntity(mesh: .generateCone(height: 0.9, radius: 0.1), materials: [fire])
        cone.orientation = simd_quatf(angle: .pi, axis: [1, 0, 0])
        cone.position = [0, -0.45, 0]
        flame.addChild(cone)
        flame.isEnabled = false
        rocket.addChild(flame)
        rider.addChild(rocket)
        return flame
    }

    private static func box(_ size: SIMD3<Float>, corner: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>) -> ModelEntity {
        let entity = ModelEntity(mesh: .generateBox(size: size, cornerRadius: corner), materials: [material])
        entity.position = position
        return entity
    }
}
