//
//  PizzaModels.swift
//  fabis-games
//
//  3D models for the pizza shop: chef, customers, pizzas, oven and furniture.
//  People face +Z.
//

import RealityKit
import UIKit

/// A walking figure (the chef or a customer).
final class PersonRig {
    let root: Entity
    let legs: [Entity]
    /// Where a carried pizza sits.
    let hands: Entity
    /// Above the head, for the customer's pizza wish and patience bar.
    let overhead: Entity

    init(root: Entity, legs: [Entity], hands: Entity, overhead: Entity) {
        self.root = root
        self.legs = legs
        self.hands = hands
        self.overhead = overhead
    }
}

enum PizzaModels {
    // MARK: - People

    static func chef(withSkates: Bool = false, withTray: Bool = false) -> PersonRig {
        let rig = person(shirt: [0.97, 0.97, 0.97], pants: [0.15, 0.15, 0.18], skin: [0.96, 0.78, 0.62])
        if withSkates {
            // Little wheels under each shoe.
            let wheel = TrackFactory.colorMaterial([0.95, 0.3, 0.6], roughness: 0.4)
            for leg in rig.legs {
                for z: Float in [-0.06, 0.12] {
                    let roller = ModelEntity(mesh: .generateCylinder(height: 0.05, radius: 0.045), materials: [wheel])
                    roller.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
                    roller.position = [0, -0.83, z]
                    leg.addChild(roller)
                }
            }
        }
        if withTray {
            let tray = ModelEntity(mesh: .generateCylinder(height: 0.02, radius: 0.36),
                                   materials: [TrackFactory.colorMaterial([0.8, 0.8, 0.82], roughness: 0.2, metallic: 1)])
            tray.position = [0, -0.03, 0]
            rig.hands.addChild(tray)
        }
        let white = TrackFactory.colorMaterial([1, 1, 1], roughness: 0.6)
        let red = TrackFactory.colorMaterial([0.85, 0.1, 0.1], roughness: 0.5)
        // Chef's hat and red neckerchief.
        let band = ModelEntity(mesh: .generateCylinder(height: 0.18, radius: 0.17), materials: [white])
        band.position = [0, 1.83, 0]
        rig.root.addChild(band)
        let puff = ModelEntity(mesh: .generateSphere(radius: 0.22), materials: [white])
        puff.position = [0, 2.02, 0]
        puff.scale = [1, 0.8, 1]
        rig.root.addChild(puff)
        rig.root.addChild(box([0.32, 0.08, 0.12], corner: 0.03, red, at: [0, 1.5, 0.12]))
        // Apron.
        rig.root.addChild(box([0.4, 0.5, 0.02], corner: 0.01, TrackFactory.colorMaterial([0.9, 0.9, 0.85], roughness: 0.8), at: [0, 1.0, 0.17]))
        return rig
    }

    /// A waiter in a black vest with a bow tie and a white napkin over the arm;
    /// the waitress has long red hair with a ponytail.
    static func waiter(female: Bool = false) -> PersonRig {
        let rig = person(shirt: [0.97, 0.97, 0.97], pants: [0.08, 0.08, 0.1], skin: female ? [0.96, 0.8, 0.68] : [0.85, 0.65, 0.5])
        if female {
            let hair = TrackFactory.colorMaterial([0.7, 0.25, 0.08], roughness: 0.8)
            let ponytail = ModelEntity(mesh: .generateSphere(radius: 0.1), materials: [hair])
            ponytail.position = [0, 1.62, -0.2]
            ponytail.scale = [0.8, 1.6, 0.8]
            rig.root.addChild(ponytail)
            let top = ModelEntity(mesh: .generateSphere(radius: 0.175), materials: [hair])
            top.position = [0, 1.74, -0.02]
            top.scale = [1.05, 0.75, 1.08]
            rig.root.addChild(top)
        }
        let black = TrackFactory.colorMaterial([0.08, 0.08, 0.1], roughness: 0.5)
        let red = TrackFactory.colorMaterial([0.8, 0.05, 0.1], roughness: 0.4)
        rig.root.addChild(box([0.44, 0.5, 0.3], corner: 0.1, black, at: [0, 1.08, 0]))
        rig.root.addChild(box([0.14, 0.07, 0.05], corner: 0.02, red, at: [0, 1.4, 0.16]))
        if !female {
            let hair = ModelEntity(mesh: .generateSphere(radius: 0.17), materials: [black])
            hair.position = [0, 1.75, -0.02]
            hair.scale = [1.05, 0.7, 1.05]
            rig.root.addChild(hair)
        }
        rig.root.addChild(box([0.12, 0.25, 0.12], corner: 0.03, TrackFactory.colorMaterial([1, 1, 1], roughness: 0.8), at: [0.3, 1.12, 0.2]))
        return rig
    }

    /// A glass jar full of coins.
    static func tipJar() -> Entity {
        let root = Entity()
        var glass = PhysicallyBasedMaterial()
        glass.baseColor = .init(tint: UIColor(red: 0.8, green: 0.95, blue: 1, alpha: 1))
        glass.roughness = .init(floatLiteral: 0.05)
        glass.blending = .transparent(opacity: .init(floatLiteral: 0.35))
        let jar = ModelEntity(mesh: .generateCylinder(height: 0.4, radius: 0.15), materials: [glass])
        jar.position = [0, 0.2, 0]
        root.addChild(jar)
        let gold = TrackFactory.colorMaterial([1, 0.8, 0.2], roughness: 0.3, metallic: 1)
        for i in 0..<9 {
            let coin = ModelEntity(mesh: .generateCylinder(height: 0.02, radius: 0.045), materials: [gold])
            coin.position = [Float(i % 3 - 1) * 0.06, 0.03 + Float(i / 3) * 0.05, Float((i * 2) % 3 - 1) * 0.05]
            coin.orientation = simd_quatf(angle: Float(i) * 0.4, axis: [1, 0, 0])
            root.addChild(coin)
        }
        return root
    }

    /// A colourful jukebox with glowing lights; faces +Z.
    static func jukebox() -> Entity {
        let root = Entity()
        let wood = TrackFactory.colorMaterial([0.5, 0.15, 0.1], roughness: 0.5)
        root.addChild(box([1.0, 1.4, 0.6], corner: 0.08, wood, at: [0, 0.7, 0]))
        let dome = ModelEntity(mesh: .generateCylinder(height: 0.6, radius: 0.5), materials: [wood])
        dome.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        dome.position = [0, 1.4, 0]
        root.addChild(dome)
        let colors: [UIColor] = [.systemPink, .systemYellow, .systemTeal, .systemPurple]
        for (i, color) in colors.enumerated() {
            root.addChild(box([0.12, 1.1, 0.04], corner: 0.03, RingVisual.glowing(color, intensity: 2), at: [Float(i) * 0.22 - 0.33, 0.85, 0.31]))
        }
        root.addChild(box([0.7, 0.3, 0.04], corner: 0.04, RingVisual.glowing(.orange, intensity: 1.5), at: [0, 1.5, 0.31]))
        return root
    }

    static func customer(seed: Int) -> PersonRig {
        let shirts: [SIMD3<Float>] = [[0.2, 0.5, 0.9], [0.9, 0.4, 0.1], [0.3, 0.7, 0.3], [0.7, 0.2, 0.6], [0.95, 0.8, 0.1], [0.1, 0.6, 0.6]]
        let pants: [SIMD3<Float>] = [[0.15, 0.2, 0.4], [0.3, 0.25, 0.2], [0.2, 0.2, 0.2]]
        let skins: [SIMD3<Float>] = [[0.96, 0.8, 0.66], [0.8, 0.6, 0.45], [0.55, 0.38, 0.26], [0.98, 0.85, 0.72]]
        let hairs: [SIMD3<Float>] = [[0.2, 0.12, 0.05], [0.9, 0.75, 0.35], [0.05, 0.05, 0.05], [0.6, 0.25, 0.1]]
        let rig = person(shirt: shirts[seed % shirts.count], pants: pants[seed % pants.count], skin: skins[seed % skins.count])
        let hair = ModelEntity(mesh: .generateSphere(radius: 0.17), materials: [TrackFactory.colorMaterial(hairs[seed % hairs.count], roughness: 0.9)])
        hair.position = [0, 1.75, -0.02]
        hair.scale = [1.05, 0.75, 1.05]
        rig.root.addChild(hair)
        return rig
    }

    private static func person(shirt: SIMD3<Float>, pants: SIMD3<Float>, skin: SIMD3<Float>) -> PersonRig {
        let shirtMaterial = TrackFactory.colorMaterial(shirt, roughness: 0.7)
        let pantsMaterial = TrackFactory.colorMaterial(pants, roughness: 0.8)
        let skinMaterial = TrackFactory.colorMaterial(skin, roughness: 0.7)
        let dark = TrackFactory.colorMaterial([0.08, 0.08, 0.1], roughness: 0.5)

        let root = Entity()
        var legs: [Entity] = []
        for side: Float in [-1, 1] {
            let hip = Entity()
            hip.position = [side * 0.11, 0.8, 0]
            hip.addChild(box([0.15, 0.75, 0.15], corner: 0.05, pantsMaterial, at: [0, -0.38, 0]))
            hip.addChild(box([0.15, 0.08, 0.24], corner: 0.03, dark, at: [0, -0.77, 0.04]))
            root.addChild(hip)
            legs.append(hip)
        }
        root.addChild(box([0.42, 0.6, 0.28], corner: 0.12, shirtMaterial, at: [0, 1.12, 0]))
        let head = ModelEntity(mesh: .generateSphere(radius: 0.16), materials: [skinMaterial])
        head.position = [0, 1.66, 0]
        root.addChild(head)
        for side: Float in [-1, 1] {
            root.addChild(box([0.04, 0.05, 0.02], corner: 0.01, dark, at: [side * 0.06, 1.69, 0.15]))
        }
        // Arms held forward, ready to carry something.
        for side: Float in [-1, 1] {
            let arm = box([0.1, 0.1, 0.42], corner: 0.04, shirtMaterial, at: [side * 0.25, 1.22, 0.16])
            root.addChild(arm)
            root.addChild(box([0.1, 0.1, 0.1], corner: 0.04, skinMaterial, at: [side * 0.25, 1.22, 0.4]))
        }
        let hands = Entity()
        hands.position = [0, 1.3, 0.42]
        root.addChild(hands)
        let overhead = Entity()
        overhead.position = [0, 2.35, 0]
        root.addChild(overhead)
        return PersonRig(root: root, legs: legs, hands: hands, overhead: overhead)
    }

    // MARK: - Pizza

    static func pizza() -> Entity {
        let root = Entity()
        let crust = ModelEntity(mesh: .generateCylinder(height: 0.05, radius: 0.3), materials: [TrackFactory.colorMaterial([0.85, 0.6, 0.3], roughness: 0.8)])
        root.addChild(crust)
        let sauce = ModelEntity(mesh: .generateCylinder(height: 0.02, radius: 0.26), materials: [TrackFactory.colorMaterial([0.8, 0.15, 0.08], roughness: 0.6)])
        sauce.position = [0, 0.03, 0]
        root.addChild(sauce)
        let cheese = ModelEntity(mesh: .generateCylinder(height: 0.02, radius: 0.23), materials: [TrackFactory.colorMaterial([1, 0.85, 0.35], roughness: 0.5)])
        cheese.position = [0, 0.04, 0]
        root.addChild(cheese)
        let salami = TrackFactory.colorMaterial([0.65, 0.1, 0.08], roughness: 0.5)
        let basil = TrackFactory.colorMaterial([0.15, 0.55, 0.15], roughness: 0.6)
        for i in 0..<6 {
            let angle = Float(i) / 6 * 2 * .pi
            let slice = ModelEntity(mesh: .generateCylinder(height: 0.02, radius: 0.05), materials: [salami])
            slice.position = [cos(angle) * 0.14, 0.055, sin(angle) * 0.14]
            root.addChild(slice)
        }
        for i in 0..<3 {
            let angle = Float(i) / 3 * 2 * .pi + 0.5
            let leaf = ModelEntity(mesh: .generateBox(size: [0.06, 0.01, 0.03], cornerRadius: 0.005), materials: [basil])
            leaf.position = [cos(angle) * 0.06, 0.06, sin(angle) * 0.06]
            root.addChild(leaf)
        }
        return root
    }

    // MARK: - Room

    /// The brick oven with a glowing opening, plus the shelf in front of it.
    static func oven() -> Entity {
        let root = Entity()
        let brick = TrackFactory.colorMaterial([0.65, 0.3, 0.2], roughness: 0.95)
        let stone = TrackFactory.colorMaterial([0.55, 0.53, 0.5], roughness: 0.9)
        root.addChild(box([3.0, 1.0, 2.0], corner: 0.08, stone, at: [0, 0.5, 0]))
        let dome = ModelEntity(mesh: .generateSphere(radius: 1.25), materials: [brick])
        dome.position = [0, 1.0, 0]
        dome.scale = [1, 0.85, 0.75]
        root.addChild(dome)
        // Glowing mouth.
        var glow = PhysicallyBasedMaterial()
        glow.baseColor = .init(tint: UIColor(red: 1, green: 0.45, blue: 0.1, alpha: 1))
        glow.emissiveColor = .init(color: UIColor(red: 1, green: 0.4, blue: 0.05, alpha: 1))
        glow.emissiveIntensity = 3
        let mouth = ModelEntity(mesh: .generateBox(size: [1.0, 0.6, 0.1], cornerRadius: 0.25), materials: [glow])
        mouth.position = [0, 1.35, 0.93]
        root.addChild(mouth)
        root.addChild(box([1.2, 0.12, 0.14], corner: 0.04, stone, at: [0, 1.72, 0.92]))
        let chimney = ModelEntity(mesh: .generateCylinder(height: 1.6, radius: 0.22), materials: [brick])
        chimney.position = [0.4, 2.6, -0.3]
        root.addChild(chimney)
        // Shelf for the finished pizzas.
        root.addChild(box([2.8, 0.1, 0.7], corner: 0.03, TrackFactory.colorMaterial([0.55, 0.35, 0.2], roughness: 0.7), at: [0, 1.05, 1.3]))
        return root
    }

    /// The shop counter with a cash register.
    static func counter(length: Float) -> Entity {
        let root = Entity()
        let wood = TrackFactory.colorMaterial([0.6, 0.38, 0.2], roughness: 0.6)
        let top = TrackFactory.colorMaterial([0.9, 0.88, 0.85], roughness: 0.3, metallic: 0.1)
        root.addChild(box([0.8, 1.0, length], corner: 0.05, wood, at: [0, 0.5, 0]))
        root.addChild(box([0.95, 0.08, length + 0.1], corner: 0.03, top, at: [0, 1.04, 0]))
        let register = box([0.35, 0.3, 0.4], corner: 0.05, TrackFactory.colorMaterial([0.2, 0.2, 0.25], roughness: 0.4, metallic: 0.5), at: [0, 1.23, -length / 2 + 0.4])
        root.addChild(register)
        return root
    }

    /// A round table with two chairs.
    static func table() -> Entity {
        let root = Entity()
        let wood = TrackFactory.colorMaterial([0.5, 0.3, 0.15], roughness: 0.7)
        let cloth = TrackFactory.colorMaterial([0.85, 0.15, 0.15], roughness: 0.8)
        let top = ModelEntity(mesh: .generateCylinder(height: 0.06, radius: 0.6), materials: [cloth])
        top.position = [0, 0.78, 0]
        root.addChild(top)
        let leg = ModelEntity(mesh: .generateCylinder(height: 0.75, radius: 0.07), materials: [wood])
        leg.position = [0, 0.38, 0]
        root.addChild(leg)
        for side: Float in [-1, 1] {
            root.addChild(box([0.45, 0.06, 0.45], corner: 0.02, wood, at: [side * 0.9, 0.48, 0]))
            root.addChild(box([0.06, 0.5, 0.45], corner: 0.02, wood, at: [side * 1.12, 0.75, 0]))
            for dz: Float in [-0.18, 0.18] {
                root.addChild(box([0.05, 0.46, 0.05], corner: 0.01, wood, at: [side * 0.9, 0.23, dz]))
            }
        }
        return root
    }

    /// Little patience bar above a customer's head: grey background and a coloured fill.
    static func patienceBar() -> (bar: Entity, fill: ModelEntity) {
        let bar = Entity()
        let background = ModelEntity(mesh: .generateBox(size: [0.62, 0.1, 0.04], cornerRadius: 0.03),
                                     materials: [TrackFactory.colorMaterial([0.2, 0.2, 0.22], roughness: 0.6)])
        bar.addChild(background)
        let fill = ModelEntity(mesh: .generateBox(size: [0.56, 0.07, 0.05], cornerRadius: 0.02),
                               materials: [RingVisual.glowing(.green, intensity: 0.8)])
        bar.addChild(fill)
        return (bar, fill)
    }

    static func box(_ size: SIMD3<Float>, corner: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>) -> ModelEntity {
        let entity = ModelEntity(mesh: .generateBox(size: size, cornerRadius: corner), materials: [material])
        entity.position = position
        return entity
    }
}
