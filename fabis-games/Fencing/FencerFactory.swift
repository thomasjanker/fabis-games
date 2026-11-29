//
//  FencerFactory.swift
//  fabis-games
//
//  Builds a fencer out of primitive shapes. The fencer faces +Z.
//

import RealityKit
import UIKit

/// The parts of a fencer that are animated.
final class FencerRig {
    let root: Entity
    /// Moves forward during a lunge and leans.
    let body: Entity
    /// Rotates around X to aim, raise or extend the sword arm.
    let swordArm: Entity
    /// The sword itself, tilted upright for blocking.
    let sword: Entity
    let legs: [Entity]

    init(root: Entity, body: Entity, swordArm: Entity, sword: Entity, legs: [Entity]) {
        self.root = root
        self.body = body
        self.swordArm = swordArm
        self.sword = sword
        self.legs = legs
    }
}

enum FencerFactory {
    static let playerColor = UIColor(red: 0.85, green: 0.1, blue: 0.1, alpha: 1)
    static let opponentColor = UIColor(red: 0.1, green: 0.35, blue: 0.9, alpha: 1)

    static func build(accent: UIColor) -> FencerRig {
        let suit = TrackFactory.colorMaterial([0.95, 0.95, 0.93], roughness: 0.7)
        let dark = TrackFactory.colorMaterial([0.1, 0.1, 0.12], roughness: 0.5)
        let steel = TrackFactory.colorMaterial([0.85, 0.86, 0.9], roughness: 0.15, metallic: 1)
        var color = PhysicallyBasedMaterial()
        color.baseColor = .init(tint: accent)
        color.roughness = .init(floatLiteral: 0.5)
        color.emissiveColor = .init(color: accent)
        color.emissiveIntensity = 0.15

        let root = Entity()
        let body = Entity()
        root.addChild(body)

        // Legs swing from the hips while walking.
        var legs: [Entity] = []
        for side: Float in [-1, 1] {
            let hip = Entity()
            hip.position = [side * 0.13, 0.9, 0]
            hip.addChild(box([0.17, 0.85, 0.17], corner: 0.06, suit, at: [0, -0.43, 0]))
            hip.addChild(box([0.16, 0.09, 0.3], corner: 0.03, dark, at: [0, -0.86, 0.06]))
            body.addChild(hip)
            legs.append(hip)
        }

        // Torso with a coloured sash and the team colour on the back.
        body.addChild(box([0.48, 0.66, 0.3], corner: 0.12, suit, at: [0, 1.25, 0]))
        let sash = box([0.5, 0.1, 0.32], corner: 0.03, color, at: [0, 1.25, 0])
        sash.orientation = simd_quatf(angle: 0.6, axis: [0, 0, 1])
        body.addChild(sash)
        body.addChild(box([0.5, 0.12, 0.32], corner: 0.04, color, at: [0, 0.95, 0]))

        // Head with the typical dark mesh mask and a white bib.
        let mask = ModelEntity(mesh: .generateSphere(radius: 0.17), materials: [dark])
        mask.position = [0, 1.75, 0.02]
        mask.scale = [0.95, 1.1, 1.05]
        body.addChild(mask)
        body.addChild(box([0.26, 0.12, 0.08], corner: 0.03, suit, at: [0, 1.58, 0.12]))
        body.addChild(box([0.36, 0.05, 0.2], corner: 0.02, color, at: [0, 1.88, -0.02]))

        // Free arm raised behind, like real fencers do.
        let freeArm = Entity()
        freeArm.position = [0.28, 1.48, 0]
        freeArm.orientation = simd_quatf(angle: 2.4, axis: [0, 0, 1]) * simd_quatf(angle: -0.5, axis: [1, 0, 0])
        freeArm.addChild(box([0.11, 0.5, 0.11], corner: 0.04, suit, at: [0, -0.25, 0]))
        body.addChild(freeArm)

        // Sword arm: hangs down along -Y; rotating the shoulder around X aims it.
        let swordArm = Entity()
        swordArm.position = [-0.28, 1.48, 0]
        swordArm.addChild(box([0.11, 0.55, 0.11], corner: 0.04, suit, at: [0, -0.27, 0]))
        swordArm.addChild(box([0.12, 0.12, 0.12], corner: 0.05, color, at: [0, -0.55, 0]))

        // The sword points along the arm (−Y) out of the hand.
        let sword = Entity()
        sword.position = [0, -0.58, 0]
        let guardDisc = ModelEntity(mesh: .generateCylinder(height: 0.02, radius: 0.08), materials: [steel])
        guardDisc.position = [0, -0.04, 0]
        sword.addChild(guardDisc)
        sword.addChild(box([0.025, 0.95, 0.025], corner: 0.008, steel, at: [0, -0.52, 0]))
        sword.addChild(box([0.04, 0.04, 0.04], corner: 0.015, color, at: [0, -1.0, 0]))
        swordArm.addChild(sword)
        body.addChild(swordArm)

        return FencerRig(root: root, body: body, swordArm: swordArm, sword: sword, legs: legs)
    }

    private static func box(_ size: SIMD3<Float>, corner: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>) -> ModelEntity {
        let entity = ModelEntity(mesh: .generateBox(size: size, cornerRadius: corner), materials: [material])
        entity.position = position
        return entity
    }
}
