//
//  CarFactory.swift
//  fabis-games
//
//  Builds a rally car out of primitive shapes with realistic materials.
//  The car faces +Z, +X is its left side.
//

import RealityKit
import UIKit

/// The entities of a car the game animates every frame.
final class CarRig {
    /// Positioned on the ground and rotated to the driving direction.
    let root: Entity
    /// Child of `root`; tilted for body roll and pitch.
    let body: Entity
    /// Front wheels, rotated around Y for steering.
    let steeringPivots: [Entity]
    /// All wheels, rotated around X while driving.
    let wheelSpinners: [Entity]
    let wheelRadius: Float
    /// Particle emitter behind the car, `nil` in the menu preview.
    let dust: Entity?

    init(root: Entity, body: Entity, steeringPivots: [Entity], wheelSpinners: [Entity], wheelRadius: Float, dust: Entity?) {
        self.root = root
        self.body = body
        self.steeringPivots = steeringPivots
        self.wheelSpinners = wheelSpinners
        self.wheelRadius = wheelRadius
        self.dust = dust
    }
}

enum CarFactory {
    private struct Proportions {
        let length: Float
        let width: Float
        let bodyHeight: Float
        let clearance: Float
        let wheelRadius: Float
        let wheelbase: Float
        let cabinLength: Float
        let cabinHeight: Float
        let cabinOffset: Float
    }

    /// Names of the main body and the glass cabin, so the crash test can dent them.
    static let shellName = "shell"
    static let cabinName = "cabin"

    /// Outer size of a car (width, height, length) with its feet at y = 0.
    static func size(of style: CarBodyStyle) -> SIMD3<Float> {
        let p = proportions(for: style)
        return [p.width + (style == .monster ? 0.9 : 0.3), p.clearance + p.bodyHeight + p.cabinHeight, p.length + 0.3]
    }

    private static func proportions(for style: CarBodyStyle) -> Proportions {
        switch style {
        case .hatchback:
            Proportions(length: 4.0, width: 1.8, bodyHeight: 0.62, clearance: 0.3, wheelRadius: 0.34,
                        wheelbase: 2.5, cabinLength: 2.1, cabinHeight: 0.55, cabinOffset: -0.35)
        case .suv:
            Proportions(length: 4.5, width: 1.95, bodyHeight: 0.75, clearance: 0.45, wheelRadius: 0.43,
                        wheelbase: 2.8, cabinLength: 2.7, cabinHeight: 0.66, cabinOffset: -0.4)
        case .coupe:
            Proportions(length: 4.4, width: 1.9, bodyHeight: 0.5, clearance: 0.24, wheelRadius: 0.35,
                        wheelbase: 2.65, cabinLength: 1.75, cabinHeight: 0.46, cabinOffset: -0.45)
        case .jeep:
            Proportions(length: 4.1, width: 2.0, bodyHeight: 0.8, clearance: 0.62, wheelRadius: 0.55,
                        wheelbase: 2.6, cabinLength: 2.1, cabinHeight: 0.78, cabinOffset: -0.5)
        case .buggy:
            Proportions(length: 3.3, width: 1.7, bodyHeight: 0.38, clearance: 0.5, wheelRadius: 0.48,
                        wheelbase: 2.3, cabinLength: 1.5, cabinHeight: 0.85, cabinOffset: -0.3)
        case .monster:
            Proportions(length: 4.4, width: 2.1, bodyHeight: 0.75, clearance: 1.25, wheelRadius: 0.98,
                        wheelbase: 2.9, cabinLength: 1.7, cabinHeight: 0.75, cabinOffset: -0.2)
        }
    }

    static func build(_ spec: CarSpec, dustColor: UIColor? = nil) -> CarRig {
        let p = proportions(for: spec.bodyStyle)
        let root = Entity()
        root.name = spec.id
        let body = Entity()
        root.addChild(body)

        let paint = paintMaterial(spec.paint)
        let stripe = paintMaterial(spec.stripe)
        let glass = glassMaterial()
        let plastic = TrackFactory.colorMaterial([0.05, 0.05, 0.055], roughness: 0.6)
        let chrome = TrackFactory.colorMaterial([0.85, 0.85, 0.87], roughness: 0.15, metallic: 1)

        let bodyBottom = p.clearance
        let bodyTop = p.clearance + p.bodyHeight
        let halfLength = p.length / 2
        let halfWidth = p.width / 2

        // Main body.
        let shell = box([p.width, p.bodyHeight, p.length], corner: 0.16, paint, at: [0, bodyBottom + p.bodyHeight / 2, 0])
        shell.name = shellName
        body.addChild(shell)

        // Glass cabin with painted roof and pillars: looks like windows all around.
        let cabinY = bodyTop + p.cabinHeight / 2 - 0.03
        if spec.bodyStyle != .buggy {
            let cabin = box([p.width * 0.86, p.cabinHeight, p.cabinLength], corner: 0.14, glass, at: [0, cabinY, p.cabinOffset])
            cabin.name = cabinName
            body.addChild(cabin)
            body.addChild(box([p.width * 0.84, 0.07, p.cabinLength * 0.82], corner: 0.03, paint, at: [0, bodyTop + p.cabinHeight - 0.02, p.cabinOffset]))
            body.addChild(box([p.width * 0.875, p.cabinHeight * 0.9, 0.14], corner: 0.03, paint, at: [0, cabinY, p.cabinOffset + 0.1]))
            body.addChild(box([p.width * 0.875, p.cabinHeight * 0.9, 0.12], corner: 0.03, paint,
                              at: [0, cabinY, p.cabinOffset - p.cabinLength / 2 + 0.12]))
        }

        // Bumpers.
        body.addChild(box([p.width * 1.01, 0.26, 0.28], corner: 0.08, plastic, at: [0, bodyBottom + 0.1, halfLength - 0.05]))
        body.addChild(box([p.width * 1.01, 0.26, 0.28], corner: 0.08, plastic, at: [0, bodyBottom + 0.1, -halfLength + 0.05]))
        // Front grille.
        body.addChild(box([p.width * 0.5, 0.16, 0.04], corner: 0.02, plastic, at: [0, bodyBottom + p.bodyHeight * 0.55, halfLength + 0.005]))

        // Headlights and taillights.
        for side: Float in [-1, 1] {
            body.addChild(box([0.38, 0.14, 0.05], corner: 0.03, lightMaterial(.white, intensity: 1.5),
                              at: [side * halfWidth * 0.66, bodyBottom + p.bodyHeight * 0.68, halfLength + 0.005]))
            body.addChild(box([0.34, 0.13, 0.05], corner: 0.03, lightMaterial(UIColor(red: 0.9, green: 0.05, blue: 0.03, alpha: 1), intensity: 1.2),
                              at: [side * halfWidth * 0.7, bodyBottom + p.bodyHeight * 0.72, -halfLength - 0.005]))
            // Side mirrors.
            body.addChild(box([0.16, 0.11, 0.18], corner: 0.04, paint,
                              at: [side * (halfWidth + 0.05), bodyTop + 0.12, p.cabinOffset + p.cabinLength / 2 - 0.2]))
            // Side stripe.
            body.addChild(box([0.02, 0.12, p.length * 0.86], corner: 0.005, stripe,
                              at: [side * (halfWidth + 0.004), bodyBottom + p.bodyHeight * 0.45, 0]))
            // Hood stripes.
            body.addChild(box([0.2, 0.012, p.length * 0.3], corner: 0.004, stripe,
                              at: [side * 0.18, bodyTop + 0.002, halfLength - p.length * 0.17]))
        }

        // Rally number on both doors.
        addNumberPlates(spec.number, to: body, x: halfWidth + 0.012, y: bodyBottom + p.bodyHeight * 0.58, z: p.cabinOffset * 0.3)

        // Style specific extras.
        switch spec.bodyStyle {
        case .hatchback:
            // Roof spoiler and a row of rally spotlights.
            body.addChild(box([p.width * 0.8, 0.06, 0.4], corner: 0.02, paint,
                              at: [0, bodyTop + p.cabinHeight - 0.02, p.cabinOffset - p.cabinLength / 2 - 0.12]))
            for x: Float in [-0.45, -0.15, 0.15, 0.45] {
                let lamp = cylinder(radius: 0.09, height: 0.08, lightMaterial(UIColor(red: 1, green: 0.97, blue: 0.85, alpha: 1), intensity: 2),
                                    at: [x, bodyBottom + 0.32, halfLength + 0.1])
                lamp.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
                body.addChild(lamp)
            }
        case .suv:
            // Roof rack and a spare wheel at the back.
            for x: Float in [-0.6, 0.6] {
                body.addChild(box([0.05, 0.06, p.cabinLength * 0.9], corner: 0.01, chrome,
                                  at: [x, bodyTop + p.cabinHeight + 0.06, p.cabinOffset]))
            }
            for z: Float in [-0.6, 0, 0.6] {
                body.addChild(box([1.3, 0.04, 0.05], corner: 0.01, chrome,
                                  at: [0, bodyTop + p.cabinHeight + 0.1, p.cabinOffset + z]))
            }
            let spare = cylinder(radius: 0.38, height: 0.26, plastic, at: [0, bodyBottom + p.bodyHeight * 0.6, -halfLength - 0.2])
            spare.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            body.addChild(spare)
            // Bull bar.
            body.addChild(box([p.width * 0.7, 0.06, 0.06], corner: 0.02, chrome, at: [0, bodyBottom + 0.4, halfLength + 0.2]))
        case .coupe:
            // Big rear wing on two struts.
            let wingZ = -halfLength + 0.35
            for x: Float in [-0.55, 0.55] {
                body.addChild(box([0.06, 0.32, 0.12], corner: 0.01, plastic, at: [x, bodyTop + 0.16, wingZ]))
            }
            body.addChild(box([p.width * 0.98, 0.05, 0.42], corner: 0.02, paint, at: [0, bodyTop + 0.34, wingZ]))
            // Front splitter.
            body.addChild(box([p.width * 0.95, 0.04, 0.2], corner: 0.01, plastic, at: [0, bodyBottom - 0.02, halfLength - 0.02]))
        case .jeep:
            let roofY = bodyTop + p.cabinHeight
            // Light bar on the roof.
            body.addChild(box([p.width * 0.8, 0.1, 0.14], corner: 0.03, plastic, at: [0, roofY + 0.08, p.cabinOffset + p.cabinLength / 2 - 0.15]))
            for x: Float in [-0.6, -0.2, 0.2, 0.6] {
                let lamp = cylinder(radius: 0.08, height: 0.06, lightMaterial(UIColor(red: 1, green: 0.97, blue: 0.85, alpha: 1), intensity: 2),
                                    at: [x, roofY + 0.08, p.cabinOffset + p.cabinLength / 2 - 0.07])
                lamp.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
                body.addChild(lamp)
            }
            // Snorkel next to the windscreen.
            body.addChild(box([0.12, p.cabinHeight + 0.2, 0.12], corner: 0.04, plastic,
                              at: [-halfWidth - 0.02, bodyTop + p.cabinHeight / 2, p.cabinOffset + p.cabinLength / 2 + 0.05]))
            // Black wheel arches, spare wheel and a sturdy bull bar.
            for z: Float in [p.wheelbase / 2, -p.wheelbase / 2] {
                for side: Float in [-1, 1] {
                    body.addChild(box([0.2, 0.14, p.wheelRadius * 2.4], corner: 0.05, plastic,
                                      at: [side * (halfWidth + 0.04), bodyBottom + 0.12, z]))
                }
            }
            let spare = cylinder(radius: 0.48, height: 0.32, plastic, at: [0, bodyBottom + p.bodyHeight * 0.6, -halfLength - 0.22])
            spare.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            body.addChild(spare)
            body.addChild(box([p.width * 0.85, 0.1, 0.1], corner: 0.03, chrome, at: [0, bodyBottom + 0.3, halfLength + 0.22]))
            for x: Float in [-0.45, 0.45] {
                body.addChild(box([0.08, 0.55, 0.08], corner: 0.02, chrome, at: [x, bodyBottom + 0.45, halfLength + 0.22]))
            }
        case .buggy, .monster:
            break
        }

        // Off-road extras.
        switch spec.bodyStyle {
        case .buggy:
            // Open roll cage with a driver in a helmet.
            let tube = TrackFactory.colorMaterial([0.12, 0.12, 0.13], roughness: 0.35, metallic: 0.8)
            let cageTop = bodyTop + p.cabinHeight
            let front = p.cabinOffset + p.cabinLength / 2, back = p.cabinOffset - p.cabinLength / 2
            for x in [-halfWidth * 0.8, halfWidth * 0.8] {
                for z in [front, back] {
                    body.addChild(box([0.07, p.cabinHeight, 0.07], corner: 0.02, tube, at: [x, bodyTop + p.cabinHeight / 2, z]))
                }
                body.addChild(box([0.07, 0.07, p.cabinLength], corner: 0.02, tube, at: [x, cageTop, p.cabinOffset]))
            }
            for z in [front, back] {
                body.addChild(box([halfWidth * 1.6, 0.07, 0.07], corner: 0.02, tube, at: [0, cageTop, z]))
            }
            body.addChild(box([0.5, 0.5, 0.5], corner: 0.08, plastic, at: [0, bodyTop + 0.25, p.cabinOffset - 0.15]))
            let helmet = ModelEntity(mesh: .generateSphere(radius: 0.2), materials: [paintMaterial(spec.stripe)])
            helmet.position = [0, bodyTop + 0.68, p.cabinOffset - 0.05]
            body.addChild(helmet)
            body.addChild(box([0.3, 0.1, 0.05], corner: 0.02, glass, at: [0, bodyTop + 0.68, p.cabinOffset + 0.13]))
            // Engine at the back.
            body.addChild(box([0.9, 0.35, 0.6], corner: 0.06, chrome, at: [0, bodyTop + 0.1, -halfLength + 0.4]))
        case .monster:
            // Light bar, exhaust stacks and a pick-up bed.
            let roofY = bodyTop + p.cabinHeight
            for x: Float in [-0.6, -0.2, 0.2, 0.6] {
                let lamp = cylinder(radius: 0.09, height: 0.07, lightMaterial(UIColor(red: 1, green: 0.97, blue: 0.85, alpha: 1), intensity: 2),
                                    at: [x, roofY + 0.1, p.cabinOffset + p.cabinLength / 2 - 0.1])
                lamp.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
                body.addChild(lamp)
            }
            for x: Float in [-0.75, 0.75] {
                body.addChild(cylinder(radius: 0.08, height: 1.3, chrome, at: [x, bodyTop + 0.55, p.cabinOffset - p.cabinLength / 2 - 0.1]))
            }
            body.addChild(box([p.width * 0.9, 0.05, 1.3], corner: 0.02, plastic, at: [0, bodyTop + 0.01, -halfLength + 0.75]))
            // Suspension struts down to the axles.
            for z in [p.wheelbase / 2, -p.wheelbase / 2] {
                body.addChild(box([p.width * 1.1, 0.14, 0.14], corner: 0.03, chrome, at: [0, p.wheelRadius, z]))
                for x: Float in [-0.6, 0.6] {
                    body.addChild(box([0.12, p.clearance - p.wheelRadius + 0.1, 0.12], corner: 0.03, stripe,
                                      at: [x, (p.clearance + p.wheelRadius) / 2, z]))
                }
            }
        default:
            break
        }

        // Wheels.
        var steeringPivots: [Entity] = []
        var spinners: [Entity] = []
        let tireWidth: Float = switch spec.bodyStyle {
        case .suv: 0.32
        case .jeep, .buggy: 0.42
        case .monster: 0.75
        default: 0.27
        }
        let wheelOut: Float = switch spec.bodyStyle {
        case .jeep: 0.16
        case .buggy: 0.3
        case .monster: 0.45
        default: 0.04
        }
        for (z, isFront) in [(p.wheelbase / 2, true), (-p.wheelbase / 2, false)] {
            for side: Float in [-1, 1] {
                let pivot = Entity()
                pivot.position = [side * (halfWidth - tireWidth / 2 + wheelOut), p.wheelRadius, z]
                let spinner = makeWheel(radius: p.wheelRadius, width: tireWidth, side: side, rim: chrome)
                pivot.addChild(spinner)
                root.addChild(pivot)
                spinners.append(spinner)
                if isFront { steeringPivots.append(pivot) }

                // Mud flap behind each wheel.
                if spec.bodyStyle != .monster && spec.bodyStyle != .buggy {
                    body.addChild(box([tireWidth, 0.3, 0.02], corner: 0.005, stripe,
                                      at: [pivot.position.x, p.clearance - 0.02, z - p.wheelRadius - 0.12]))
                }
            }
        }

        // Dust trail.
        var dust: Entity?
        if let dustColor {
            let emitter = Entity()
            emitter.position = [0, 0.25, -p.wheelbase / 2 - 0.3]
            emitter.components.set(dustEmitter(color: dustColor, width: p.width))
            root.addChild(emitter)
            dust = emitter
        }

        return CarRig(root: root, body: body, steeringPivots: steeringPivots, wheelSpinners: spinners,
                      wheelRadius: p.wheelRadius, dust: dust)
    }

    // MARK: - Parts

    private static func makeWheel(radius: Float, width: Float, side: Float, rim: PhysicallyBasedMaterial) -> Entity {
        let spinner = Entity()
        let tireMaterial = TrackFactory.colorMaterial([0.04, 0.04, 0.04], roughness: 0.92)
        let spokeMaterial = TrackFactory.colorMaterial([0.18, 0.18, 0.2], roughness: 0.4, metallic: 0.8)

        // Cylinders are generated along Y; rotate them so the axle points along X.
        let axle = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
        let tire = cylinder(radius: radius, height: width, tireMaterial, at: .zero)
        tire.orientation = axle
        spinner.addChild(tire)
        let rimEntity = cylinder(radius: radius * 0.62, height: width + 0.02, rim, at: .zero)
        rimEntity.orientation = axle
        spinner.addChild(rimEntity)

        // Five spokes on the outer side make the rotation visible.
        let outer = side * (width / 2 + 0.015)
        for i in 0..<5 {
            let spoke = box([0.025, radius * 1.15, 0.07], corner: 0.01, spokeMaterial, at: [outer, 0, 0])
            spoke.orientation = simd_quatf(angle: Float(i) * 2 * .pi / 5, axis: [1, 0, 0])
            spinner.addChild(spoke)
        }
        let hub = cylinder(radius: radius * 0.16, height: width + 0.05, spokeMaterial, at: .zero)
        hub.orientation = axle
        spinner.addChild(hub)
        return spinner
    }

    private static func addNumberPlates(_ number: Int, to body: Entity, x: Float, y: Float, z: Float) {
        let plateMaterial = TrackFactory.colorMaterial([0.97, 0.97, 0.97], roughness: 0.5)
        let textMaterial = TrackFactory.colorMaterial([0.05, 0.05, 0.05], roughness: 0.5)
        let text = MeshResource.generateText(
            "\(number)",
            extrusionDepth: 0.01,
            font: .systemFont(ofSize: 0.32, weight: .heavy),
            containerFrame: .zero,
            alignment: .center,
            lineBreakMode: .byClipping
        )
        let textCenter = text.bounds.center

        for side: Float in [-1, 1] {
            let plate = box([0.015, 0.42, 0.56], corner: 0.006, plateMaterial, at: [side * x, y, z])
            body.addChild(plate)

            // Text is generated in the XY plane facing +Z; turn it to face outwards.
            let label = ModelEntity(mesh: text, materials: [textMaterial])
            let holder = Entity()
            holder.position = [side * (x + 0.01), y, z]
            holder.orientation = simd_quatf(angle: side * .pi / 2, axis: [0, 1, 0])
            label.position = -textCenter
            holder.addChild(label)
            body.addChild(holder)
        }
    }

    private static func dustEmitter(color: UIColor, width: Float) -> ParticleEmitterComponent {
        var emitter = ParticleEmitterComponent()
        emitter.emitterShape = .box
        emitter.emitterShapeSize = [width * 0.9, 0.1, 0.4]
        emitter.birthLocation = .volume
        emitter.birthDirection = .local
        emitter.emissionDirection = [0, 0.35, -1]
        emitter.speed = 1.2
        emitter.speedVariation = 0.6
        emitter.particlesInheritTransform = false
        emitter.mainEmitter.birthRate = 0
        emitter.mainEmitter.lifeSpan = 1.6
        emitter.mainEmitter.lifeSpanVariation = 0.4
        emitter.mainEmitter.size = 0.35
        emitter.mainEmitter.sizeVariation = 0.1
        emitter.mainEmitter.sizeMultiplierAtEndOfLifespan = 5
        emitter.mainEmitter.dampingFactor = 1.5
        emitter.mainEmitter.acceleration = [0, 0.25, 0]
        emitter.mainEmitter.angularSpeedVariation = 1
        emitter.mainEmitter.opacityCurve = .gradualFadeInOut
        emitter.mainEmitter.isLightingEnabled = true
        emitter.mainEmitter.color = .evolving(
            start: .single(color.withAlphaComponent(0.55)),
            end: .single(color.withAlphaComponent(0))
        )
        return emitter
    }

    // MARK: - Helpers

    private static func box(_ size: SIMD3<Float>, corner: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>) -> ModelEntity {
        let entity = ModelEntity(mesh: .generateBox(size: size, cornerRadius: corner), materials: [material])
        entity.position = position
        return entity
    }

    private static func cylinder(radius: Float, height: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>) -> ModelEntity {
        let entity = ModelEntity(mesh: .generateCylinder(height: height, radius: radius), materials: [material])
        entity.position = position
        return entity
    }

    /// Glossy car paint with a clear coat.
    private static func paintMaterial(_ color: UIColor) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.metallic = .init(floatLiteral: 0.45)
        material.roughness = .init(floatLiteral: 0.32)
        material.clearcoat = .init(floatLiteral: 1)
        material.clearcoatRoughness = .init(floatLiteral: 0.05)
        return material
    }

    private static func glassMaterial() -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: UIColor(red: 0.04, green: 0.06, blue: 0.08, alpha: 1))
        material.metallic = .init(floatLiteral: 0.2)
        material.roughness = .init(floatLiteral: 0.04)
        material.clearcoat = .init(floatLiteral: 1)
        material.clearcoatRoughness = .init(floatLiteral: 0)
        return material
    }

    private static func lightMaterial(_ color: UIColor, intensity: Float) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.emissiveColor = .init(color: color)
        material.emissiveIntensity = intensity
        material.roughness = .init(floatLiteral: 0.2)
        return material
    }
}
