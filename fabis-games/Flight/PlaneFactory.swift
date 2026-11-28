//
//  PlaneFactory.swift
//  fabis-games
//
//  Builds the three planes out of primitive shapes. Planes face +Z, +X is the left wing.
//

import RealityKit
import UIKit

/// The entities of a plane the game animates.
final class PlaneRig {
    let root: Entity
    /// Spins around Z; `nil` for the jet.
    let propeller: Entity?
    /// Smoke trail emitter at the tail, `nil` in the menu preview.
    let smoke: Entity?
    /// Flames of the bought booster nozzles, shown while boosting.
    let boosterFlames: [Entity]

    init(root: Entity, propeller: Entity?, smoke: Entity?, boosterFlames: [Entity] = []) {
        self.root = root
        self.propeller = propeller
        self.smoke = smoke
        self.boosterFlames = boosterFlames
    }
}

enum PlaneFactory {
    static func build(_ spec: PlaneSpec, withSmoke: Bool = false, withBoosters: Bool = false) -> PlaneRig {
        let root = Entity()
        root.name = spec.id
        let paint = paintMaterial(spec.paint)
        let accent = paintMaterial(spec.accent)
        let dark = TrackFactory.colorMaterial([0.06, 0.06, 0.07], roughness: 0.6)
        let metal = TrackFactory.colorMaterial([0.8, 0.8, 0.82], roughness: 0.2, metallic: 1)
        let glass = glassMaterial()

        var propeller: Entity?
        let tailZ: Float

        switch spec.style {
        case .biplane:
            root.addChild(box([1.0, 1.0, 5.4], corner: 0.3, paint, at: [0, 0, 0]))
            root.addChild(cylinder(radius: 0.58, length: 0.6, accent, at: [0, 0, 2.75], axis: .z))
            // Two wings with struts.
            root.addChild(box([8.0, 0.12, 1.4], corner: 0.05, accent, at: [0, -0.45, 0.9]))
            root.addChild(box([8.6, 0.12, 1.45], corner: 0.05, paint, at: [0, 1.05, 1.1]))
            for x: Float in [-2.8, -0.6, 0.6, 2.8] {
                root.addChild(box([0.07, 1.5, 0.07], corner: 0.02, dark, at: [x, 0.3, 1.0]))
            }
            // Open cockpit with pilot.
            root.addChild(box([0.7, 0.25, 0.8], corner: 0.08, dark, at: [0, 0.55, -0.5]))
            root.addChild(sphere(radius: 0.24, TrackFactory.colorMaterial([0.45, 0.28, 0.15], roughness: 0.7), at: [0, 0.85, -0.5]))
            // Tail.
            root.addChild(box([3.0, 0.1, 0.9], corner: 0.04, accent, at: [0, 0.15, -2.55]))
            root.addChild(box([0.1, 1.3, 1.0], corner: 0.04, paint, at: [0, 0.75, -2.55]))
            // Landing gear.
            for x: Float in [-0.6, 0.6] {
                root.addChild(box([0.06, 0.8, 0.06], corner: 0.02, dark, at: [x, -0.75, 1.5]))
                root.addChild(cylinder(radius: 0.32, length: 0.15, dark, at: [x, -1.15, 1.5], axis: .x))
            }
            propeller = makePropeller(blades: 2, radius: 1.35, at: [0, 0, 3.1], hub: accent)
            tailZ = -3.0
        case .stunt:
            root.addChild(box([1.0, 1.05, 6.0], corner: 0.42, paint, at: [0, 0, 0]))
            root.addChild(box([8.4, 0.15, 1.6], corner: 0.07, paint, at: [0, -0.35, 0.5]))
            // Black wing tips and stripes.
            for side: Float in [-1, 1] {
                root.addChild(box([1.2, 0.17, 1.62], corner: 0.07, accent, at: [side * 3.6, -0.35, 0.5]))
                root.addChild(box([0.02, 0.2, 4.5], corner: 0.01, accent, at: [side * 0.51, 0.1, -0.3]))
            }
            // Bubble canopy.
            let canopy = sphere(radius: 0.5, glass, at: [0, 0.6, 0.1])
            canopy.scale = [0.9, 0.85, 1.7]
            root.addChild(canopy)
            root.addChild(box([3.0, 0.1, 0.9], corner: 0.04, paint, at: [0, 0.1, -2.75]))
            root.addChild(box([0.1, 1.2, 1.0], corner: 0.04, accent, at: [0, 0.7, -2.75]))
            for x: Float in [-0.8, 0.8] {
                root.addChild(box([0.18, 0.5, 0.6], corner: 0.08, paint, at: [x, -0.8, 0.7]))
            }
            propeller = makePropeller(blades: 3, radius: 1.2, at: [0, 0, 3.15], hub: accent)
            tailZ = -3.2
        case .jet:
            root.addChild(cylinder(radius: 0.72, length: 7.0, paint, at: [0, 0, 0], axis: .z))
            let nose = ModelEntity(mesh: .generateCone(height: 1.8, radius: 0.72), materials: [accent])
            nose.position = [0, 0, 4.4]
            nose.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            root.addChild(nose)
            // Swept wings.
            for side: Float in [-1, 1] {
                let wing = box([3.8, 0.14, 2.2], corner: 0.06, paint, at: [side * 2.2, -0.15, -0.6])
                wing.orientation = simd_quatf(angle: side * 0.45, axis: [0, 1, 0])
                root.addChild(wing)
                root.addChild(box([0.9, 0.16, 0.5], corner: 0.05, accent, at: [side * 3.6, -0.15, -1.45]))
                // Twin tail fins.
                let fin = box([0.1, 1.4, 1.3], corner: 0.05, accent, at: [side * 0.5, 0.95, -3.0])
                fin.orientation = simd_quatf(angle: side * 0.25, axis: [0, 0, 1])
                root.addChild(fin)
                let stabilizer = box([1.6, 0.1, 1.0], corner: 0.04, paint, at: [side * 1.1, 0, -3.1])
                stabilizer.orientation = simd_quatf(angle: side * 0.4, axis: [0, 1, 0])
                root.addChild(stabilizer)
            }
            let canopy = sphere(radius: 0.55, glass, at: [0, 0.6, 1.8])
            canopy.scale = [0.85, 0.75, 2.0]
            root.addChild(canopy)
            // Glowing engine nozzle.
            root.addChild(cylinder(radius: 0.55, length: 0.5, metal, at: [0, 0, -3.65], axis: .z))
            var glow = PhysicallyBasedMaterial()
            glow.baseColor = .init(tint: UIColor(red: 0.9, green: 0.35, blue: 0.05, alpha: 1))
            glow.emissiveColor = .init(color: UIColor(red: 1, green: 0.4, blue: 0.05, alpha: 1))
            glow.emissiveIntensity = 1.5
            root.addChild(cylinder(radius: 0.3, length: 0.05, glow, at: [0, 0, -3.92], axis: .z))
            tailZ = -4.0
        }

        var smoke: Entity?
        if withSmoke {
            let emitter = Entity()
            emitter.position = [0, 0, tailZ]
            emitter.components.set(smokeEmitter())
            root.addChild(emitter)
            smoke = emitter
        }
        let flames = withBoosters ? addBoosters(to: root, style: spec.style) : []
        return PlaneRig(root: root, propeller: propeller, smoke: smoke, boosterFlames: flames)
    }

    /// Two rocket nozzles under the wings. Returns their flames (hidden until boosting).
    private static func addBoosters(to root: Entity, style: PlaneStyle) -> [Entity] {
        let casing = TrackFactory.colorMaterial([0.25, 0.26, 0.3], roughness: 0.3, metallic: 0.9)
        let stripe = TrackFactory.colorMaterial([0.95, 0.15, 0.1], roughness: 0.4)
        var flame = PhysicallyBasedMaterial()
        flame.baseColor = .init(tint: UIColor(red: 1, green: 0.6, blue: 0.1, alpha: 1))
        flame.emissiveColor = .init(color: UIColor(red: 1, green: 0.55, blue: 0.1, alpha: 1))
        flame.emissiveIntensity = 6
        var core = PhysicallyBasedMaterial()
        core.baseColor = .init(tint: .white)
        core.emissiveColor = .init(color: UIColor(red: 1, green: 0.95, blue: 0.7, alpha: 1))
        core.emissiveIntensity = 8

        let y: Float = style == .biplane ? -0.75 : -0.65
        let x: Float = style == .jet ? 2.0 : 1.8
        var flames: [Entity] = []
        for side: Float in [-1, 1] {
            let pod = cylinder(radius: 0.3, length: 2.0, casing, at: [side * x, y, 0.2], axis: .z)
            root.addChild(pod)
            root.addChild(cylinder(radius: 0.32, length: 0.25, stripe, at: [side * x, y, 0.9], axis: .z))
            let tip = ModelEntity(mesh: .generateCone(height: 0.5, radius: 0.3), materials: [casing])
            tip.position = [side * x, y, 1.45]
            tip.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            root.addChild(tip)

            // Flame cones pointing backwards.
            let fire = Entity()
            fire.position = [side * x, y, -0.8]
            let outer = ModelEntity(mesh: .generateCone(height: 1.8, radius: 0.28), materials: [flame])
            outer.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
            outer.position = [0, 0, -0.9]
            fire.addChild(outer)
            let inner = ModelEntity(mesh: .generateCone(height: 1.0, radius: 0.15), materials: [core])
            inner.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
            inner.position = [0, 0, -0.5]
            fire.addChild(inner)
            fire.isEnabled = false
            root.addChild(fire)
            flames.append(fire)
        }
        return flames
    }

    // MARK: - Parts

    private static func makePropeller(blades: Int, radius: Float, at position: SIMD3<Float>, hub: PhysicallyBasedMaterial) -> Entity {
        let propeller = Entity()
        propeller.position = position
        let wood = TrackFactory.colorMaterial([0.35, 0.22, 0.12], roughness: 0.5)
        for i in 0..<blades {
            let blade = box([0.22, radius, 0.05], corner: 0.04, wood, at: .zero)
            let angle = Float(i) / Float(blades) * 2 * .pi
            blade.position = simd_quatf(angle: angle, axis: [0, 0, 1]).act([0, radius / 2, 0])
            blade.orientation = simd_quatf(angle: angle, axis: [0, 0, 1])
            propeller.addChild(blade)
        }
        propeller.addChild(sphere(radius: 0.22, hub, at: [0, 0, 0.1]))
        return propeller
    }

    private static func smokeEmitter() -> ParticleEmitterComponent {
        var emitter = ParticleEmitterComponent()
        emitter.emitterShape = .sphere
        emitter.emitterShapeSize = [0.3, 0.3, 0.3]
        emitter.birthLocation = .volume
        emitter.birthDirection = .local
        emitter.emissionDirection = [0, 0, -1]
        emitter.speed = 0.5
        emitter.particlesInheritTransform = false
        emitter.mainEmitter.birthRate = 60
        emitter.mainEmitter.lifeSpan = 2.5
        emitter.mainEmitter.size = 0.4
        emitter.mainEmitter.sizeMultiplierAtEndOfLifespan = 6
        emitter.mainEmitter.dampingFactor = 0.5
        emitter.mainEmitter.opacityCurve = .gradualFadeInOut
        emitter.mainEmitter.isLightingEnabled = true
        emitter.mainEmitter.color = .evolving(
            start: .single(UIColor(white: 1, alpha: 0.7)),
            end: .single(UIColor(white: 1, alpha: 0))
        )
        return emitter
    }

    private enum Axis { case x, y, z }

    private static func box(_ size: SIMD3<Float>, corner: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>) -> ModelEntity {
        let entity = ModelEntity(mesh: .generateBox(size: size, cornerRadius: corner), materials: [material])
        entity.position = position
        return entity
    }

    private static func sphere(radius: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>) -> ModelEntity {
        let entity = ModelEntity(mesh: .generateSphere(radius: radius), materials: [material])
        entity.position = position
        return entity
    }

    /// Cylinders are generated along Y; this turns them to the requested axis.
    private static func cylinder(radius: Float, length: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>, axis: Axis) -> ModelEntity {
        let entity = ModelEntity(mesh: .generateCylinder(height: length, radius: radius), materials: [material])
        entity.position = position
        switch axis {
        case .x: entity.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
        case .y: break
        case .z: entity.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        }
        return entity
    }

    private static func paintMaterial(_ color: UIColor) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.metallic = .init(floatLiteral: 0.35)
        material.roughness = .init(floatLiteral: 0.3)
        material.clearcoat = .init(floatLiteral: 1)
        material.clearcoatRoughness = .init(floatLiteral: 0.05)
        return material
    }

    private static func glassMaterial() -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: UIColor(red: 0.08, green: 0.12, blue: 0.18, alpha: 1))
        material.metallic = .init(floatLiteral: 0.3)
        material.roughness = .init(floatLiteral: 0.03)
        material.clearcoat = .init(floatLiteral: 1)
        return material
    }
}
