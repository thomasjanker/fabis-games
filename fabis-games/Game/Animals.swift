//
//  Animals.swift
//  fabis-games
//
//  Animals that wander across the road. Hitting one costs coins.
//

import RealityKit
import UIKit

enum AnimalKind: CaseIterable {
    case deer
    case boar
    case camel
    case moose
    case cow
    case goat
    case crab

    /// The animals living in a landscape.
    static func kinds(for theme: TrackTheme) -> [AnimalKind] {
        switch theme {
        case .forest: [.deer, .boar]
        case .desert: [.camel]
        case .snow: [.moose]
        }
    }

    /// Collision radius in meters.
    var radius: Float {
        switch self {
        case .deer: 0.8
        case .boar: 0.7
        case .camel: 1.1
        case .moose: 1.2
        case .cow: 1.2
        case .goat: 0.6
        case .crab: 0.5
        }
    }

    /// Walking speed in m/s.
    var walkSpeed: Float {
        switch self {
        case .deer: 1.6
        case .boar: 1.9
        case .camel: 1.2
        case .moose: 1.3
        case .cow: 0.9
        case .goat: 1.5
        case .crab: 1.1
        }
    }
}

/// One animal on the track and its walking state.
final class Animal {
    enum State {
        case walking
        case pausing(remaining: Float)
        /// Ran away after being hit; comes back next lap.
        case fleeing
    }

    let kind: AnimalKind
    let root: Entity
    let legs: [Entity]
    /// Track sample the animal crosses the road at.
    let trackIndex: Int
    /// Sideways position relative to the centre line (positive = left of the driving direction).
    var lateral: Float = 0
    var direction: Float = 1
    var state: State = .walking
    var legPhase: Float = 0

    init(kind: AnimalKind, root: Entity, legs: [Entity], trackIndex: Int) {
        self.kind = kind
        self.root = root
        self.legs = legs
        self.trackIndex = trackIndex
    }

    var isActive: Bool {
        if case .fleeing = state { return false }
        return true
    }
}

enum AnimalFactory {
    private struct Shape {
        let bodyLength: Float
        let bodyHeight: Float
        let bodyWidth: Float
        let legLength: Float
        let legThickness: Float
        let neckLength: Float
        let neckTilt: Float
        let headLength: Float
        let fur: SIMD3<Float>
        let dark: SIMD3<Float>
    }

    private static func shape(for kind: AnimalKind) -> Shape {
        switch kind {
        case .deer:
            Shape(bodyLength: 1.2, bodyHeight: 0.5, bodyWidth: 0.42, legLength: 0.8, legThickness: 0.08,
                  neckLength: 0.55, neckTilt: 0.45, headLength: 0.32, fur: [0.55, 0.34, 0.18], dark: [0.25, 0.16, 0.1])
        case .boar:
            Shape(bodyLength: 1.15, bodyHeight: 0.6, bodyWidth: 0.5, legLength: 0.35, legThickness: 0.11,
                  neckLength: 0.15, neckTilt: 1.2, headLength: 0.4, fur: [0.24, 0.19, 0.16], dark: [0.12, 0.1, 0.09])
        case .camel:
            Shape(bodyLength: 1.6, bodyHeight: 0.7, bodyWidth: 0.6, legLength: 1.25, legThickness: 0.12,
                  neckLength: 0.95, neckTilt: 0.75, headLength: 0.45, fur: [0.78, 0.6, 0.38], dark: [0.55, 0.4, 0.25])
        case .moose:
            Shape(bodyLength: 1.9, bodyHeight: 0.9, bodyWidth: 0.72, legLength: 1.1, legThickness: 0.14,
                  neckLength: 0.55, neckTilt: 0.9, headLength: 0.6, fur: [0.28, 0.2, 0.14], dark: [0.15, 0.11, 0.08])
        case .cow:
            Shape(bodyLength: 1.8, bodyHeight: 0.85, bodyWidth: 0.75, legLength: 0.75, legThickness: 0.15,
                  neckLength: 0.35, neckTilt: 1.0, headLength: 0.5, fur: [0.95, 0.94, 0.9], dark: [0.1, 0.09, 0.09])
        case .goat:
            Shape(bodyLength: 0.85, bodyHeight: 0.42, bodyWidth: 0.36, legLength: 0.5, legThickness: 0.07,
                  neckLength: 0.35, neckTilt: 0.5, headLength: 0.28, fur: [0.88, 0.86, 0.82], dark: [0.35, 0.3, 0.26])
        case .crab:
            Shape(bodyLength: 0.55, bodyHeight: 0.25, bodyWidth: 0.85, legLength: 0.22, legThickness: 0.07,
                  neckLength: 0.01, neckTilt: 0, headLength: 0.12, fur: [0.9, 0.25, 0.1], dark: [0.55, 0.1, 0.05])
        }
    }

    /// Builds an animal facing +Z with its feet at y = 0. Returns the root and the four leg pivots.
    static func build(_ kind: AnimalKind) -> (root: Entity, legs: [Entity]) {
        let s = shape(for: kind)
        let fur = TrackFactory.colorMaterial(s.fur, roughness: 0.95)
        let dark = TrackFactory.colorMaterial(s.dark, roughness: 0.9)
        let bone = TrackFactory.colorMaterial([0.88, 0.84, 0.74], roughness: 0.6)
        let root = Entity()
        root.name = "animal"

        let bodyY = s.legLength + s.bodyHeight / 2
        root.addChild(box([s.bodyWidth, s.bodyHeight, s.bodyLength], corner: min(s.bodyHeight, s.bodyWidth) * 0.4, fur, at: [0, bodyY, 0]))

        // Legs hang from pivots at the hips/shoulders so they can swing.
        var legs: [Entity] = []
        for z in [s.bodyLength * 0.38, -s.bodyLength * 0.38] {
            for x in [s.bodyWidth * 0.3, -s.bodyWidth * 0.3] {
                let pivot = Entity()
                pivot.position = [x, s.legLength + 0.05, z]
                pivot.addChild(box([s.legThickness, s.legLength + 0.05, s.legThickness], corner: s.legThickness * 0.4, fur,
                                   at: [0, -(s.legLength + 0.05) / 2, 0]))
                pivot.addChild(box([s.legThickness * 1.15, 0.08, s.legThickness * 1.3], corner: 0.02, dark,
                                   at: [0, -s.legLength - 0.01, 0.01]))
                root.addChild(pivot)
                legs.append(pivot)
            }
        }

        // Neck and head at the front.
        let shoulder = SIMD3<Float>(0, bodyY + s.bodyHeight * 0.25, s.bodyLength / 2 - 0.1)
        let neck = Entity()
        neck.position = shoulder
        neck.orientation = simd_quatf(angle: s.neckTilt, axis: [1, 0, 0])
        neck.addChild(box([s.bodyWidth * 0.45, s.neckLength, s.bodyWidth * 0.45], corner: s.bodyWidth * 0.15, fur,
                          at: [0, s.neckLength / 2, 0]))
        root.addChild(neck)
        let neckTop = shoulder + simd_quatf(angle: s.neckTilt, axis: [1, 0, 0]).act([0, s.neckLength, 0])
        let head = Entity()
        head.position = neckTop
        head.addChild(box([s.bodyWidth * 0.5, s.headLength * 0.55, s.headLength], corner: s.headLength * 0.18, fur,
                          at: [0, 0, s.headLength * 0.35]))
        // Dark nose and two eyes.
        head.addChild(box([s.bodyWidth * 0.4, s.headLength * 0.35, 0.08], corner: 0.03, dark, at: [0, -0.02, s.headLength * 0.85]))
        for side: Float in [-1, 1] {
            head.addChild(box([0.04, 0.05, 0.05], corner: 0.015, TrackFactory.colorMaterial([0.02, 0.02, 0.02], roughness: 0.2),
                              at: [side * s.bodyWidth * 0.26, s.headLength * 0.1, s.headLength * 0.45]))
            // Ears.
            head.addChild(box([0.05, 0.16, 0.1], corner: 0.02, fur, at: [side * s.bodyWidth * 0.22, s.headLength * 0.32, s.headLength * 0.05]))
        }
        root.addChild(head)

        // Tail.
        root.addChild(box([0.08, 0.22, 0.08], corner: 0.03, kind == .deer ? bone : dark,
                          at: [0, bodyY + s.bodyHeight * 0.2, -s.bodyLength / 2 - 0.03]))

        switch kind {
        case .deer:
            for side: Float in [-1, 1] {
                let antler = box([0.04, 0.35, 0.04], corner: 0.015, bone, at: neckTop + [side * 0.1, s.headLength * 0.45, 0])
                antler.orientation = simd_quatf(angle: side * 0.35, axis: [0, 0, 1])
                root.addChild(antler)
            }
        case .boar:
            for side: Float in [-1, 1] {
                head.addChild(box([0.04, 0.12, 0.04], corner: 0.015, bone, at: [side * 0.13, -0.1, s.headLength * 0.8]))
            }
        case .camel:
            let hump = ModelEntity(mesh: .generateSphere(radius: s.bodyHeight * 0.55), materials: [fur])
            hump.position = [0, bodyY + s.bodyHeight * 0.45, -0.05]
            hump.scale = [0.8, 0.9, 1.2]
            root.addChild(hump)
        case .moose:
            // Wide, flat antlers.
            for side: Float in [-1, 1] {
                let antler = box([0.6, 0.06, 0.35], corner: 0.03, bone, at: neckTop + [side * 0.38, s.headLength * 0.45, -0.05])
                antler.orientation = simd_quatf(angle: side * 0.3, axis: [0, 0, 1])
                root.addChild(antler)
            }
        case .cow:
            // Black spots, small horns and a pink udder.
            let spot = TrackFactory.colorMaterial([0.08, 0.07, 0.07], roughness: 0.9)
            for (x, y, z, w) in [(1, 0.1, 0.3, 0.5), (-1, -0.05, -0.35, 0.6), (1, -0.1, -0.5, 0.35), (-1, 0.15, 0.45, 0.4)] as [(Float, Float, Float, Float)] {
                root.addChild(box([0.02, w * 0.7, w], corner: 0.01, spot, at: [x * (s.bodyWidth / 2 + 0.005), bodyY + y, z]))
            }
            root.addChild(box([s.bodyWidth * 0.9, 0.02, 0.5], corner: 0.01, spot, at: [0, bodyY + s.bodyHeight / 2 + 0.005, -0.2]))
            root.addChild(box([0.3, 0.14, 0.3], corner: 0.06, TrackFactory.colorMaterial([0.95, 0.65, 0.65], roughness: 0.7),
                              at: [0, s.legLength - 0.02, -s.bodyLength * 0.2]))
            for side: Float in [-1, 1] {
                head.addChild(box([0.18, 0.05, 0.05], corner: 0.02, bone, at: [side * 0.22, s.headLength * 0.32, 0.05]))
            }
        case .goat:
            // Curved horns and a little beard.
            for side: Float in [-1, 1] {
                let horn = box([0.04, 0.25, 0.05], corner: 0.015, TrackFactory.colorMaterial([0.4, 0.35, 0.3], roughness: 0.7),
                               at: [side * 0.07, s.headLength * 0.4, -0.05])
                horn.orientation = simd_quatf(angle: -0.6, axis: [1, 0, 0])
                head.addChild(horn)
            }
            head.addChild(box([0.05, 0.14, 0.05], corner: 0.02, fur, at: [0, -s.headLength * 0.4, s.headLength * 0.55]))
        case .crab:
            // Two big claws in front and eyes on stalks.
            for side: Float in [-1, 1] {
                root.addChild(box([0.22, 0.16, 0.3], corner: 0.06, fur, at: [side * 0.42, bodyY, s.bodyLength / 2 + 0.15]))
                root.addChild(box([0.03, 0.14, 0.03], corner: 0.01, fur, at: [side * 0.1, bodyY + 0.18, s.bodyLength / 2 - 0.05]))
                root.addChild(box([0.07, 0.07, 0.07], corner: 0.03, TrackFactory.colorMaterial([0.02, 0.02, 0.02], roughness: 0.2),
                                  at: [side * 0.1, bodyY + 0.27, s.bodyLength / 2 - 0.05]))
            }
        }

        return (root, legs)
    }

    private static func box(_ size: SIMD3<Float>, corner: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>) -> ModelEntity {
        let entity = ModelEntity(mesh: .generateBox(size: size, cornerRadius: corner), materials: [material])
        entity.position = position
        return entity
    }
}
