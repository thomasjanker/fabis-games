//
//  IslandModels.swift
//  fabis-games
//
//  3D models for the island game: the lumberjack, trees and a boat that is
//  built plank by plank. Everything faces +Z.
//

import RealityKit
import UIKit

/// The lumberjack with a swinging axe arm.
final class LumberjackRig {
    let root: Entity
    let legs: [Entity]
    /// Shoulder pivot of the axe arm; rotated around X for a swing.
    let axeArm: Entity
    /// Logs carried on the back, shown one by one.
    let logs: [Entity]

    init(root: Entity, legs: [Entity], axeArm: Entity, logs: [Entity]) {
        self.root = root
        self.legs = legs
        self.axeArm = axeArm
        self.logs = logs
    }
}

/// Something to chop or mine (tree, ore rock, crystal); `pivot` sits at its foot.
final class TreeModel {
    let root: Entity
    let pivot: Entity
    let stump: Entity

    init(root: Entity, pivot: Entity, stump: Entity) {
        self.root = root
        self.pivot = pivot
        self.stump = stump
    }
}

/// A vehicle (boat, steamship, yacht or rocket) built part by part.
/// `sail` is the finishing touch that appears when it's complete; `flame` burns during a rocket launch.
final class BoatModel {
    let root: Entity
    let planks: [Entity]
    let sail: Entity
    let flame: Entity?

    init(root: Entity, planks: [Entity], sail: Entity, flame: Entity? = nil) {
        self.root = root
        self.planks = planks
        self.sail = sail
        self.flame = flame
    }

    func show(planksBuilt: Int) {
        for (index, plank) in planks.enumerated() {
            plank.isEnabled = index < planksBuilt
        }
        sail.isEnabled = planksBuilt >= planks.count
    }
}

enum IslandModels {
    static let wood = TrackFactory.colorMaterial([0.55, 0.36, 0.2], roughness: 0.85)
    static let darkWood = TrackFactory.colorMaterial([0.38, 0.24, 0.13], roughness: 0.9)

    // MARK: - Lumberjack

    static func lumberjack() -> LumberjackRig {
        let shirt = TrackFactory.colorMaterial([0.8, 0.12, 0.1], roughness: 0.8)
        let check = TrackFactory.colorMaterial([0.15, 0.1, 0.1], roughness: 0.8)
        let pants = TrackFactory.colorMaterial([0.15, 0.25, 0.5], roughness: 0.85)
        let skin = TrackFactory.colorMaterial([0.95, 0.76, 0.6], roughness: 0.7)
        let dark = TrackFactory.colorMaterial([0.12, 0.08, 0.06], roughness: 0.6)
        let beard = TrackFactory.colorMaterial([0.55, 0.3, 0.12], roughness: 0.9)
        let steel = TrackFactory.colorMaterial([0.75, 0.77, 0.8], roughness: 0.25, metallic: 1)

        let root = Entity()
        var legs: [Entity] = []
        for side: Float in [-1, 1] {
            let hip = Entity()
            hip.position = [side * 0.12, 0.8, 0]
            hip.addChild(box([0.16, 0.75, 0.16], 0.05, pants, at: [0, -0.38, 0]))
            hip.addChild(box([0.17, 0.1, 0.26], 0.03, dark, at: [0, -0.77, 0.04]))
            root.addChild(hip)
            legs.append(hip)
        }
        // Checked shirt: red body with dark stripes.
        root.addChild(box([0.46, 0.62, 0.3], 0.12, shirt, at: [0, 1.12, 0]))
        for y: Float in [0.98, 1.16, 1.34] {
            root.addChild(box([0.47, 0.04, 0.31], 0.01, check, at: [0, y, 0]))
        }
        let head = ModelEntity(mesh: .generateSphere(radius: 0.17), materials: [skin])
        head.position = [0, 1.66, 0]
        root.addChild(head)
        root.addChild(box([0.26, 0.14, 0.1], 0.05, beard, at: [0, 1.57, 0.12]))
        for side: Float in [-1, 1] {
            root.addChild(box([0.04, 0.05, 0.02], 0.01, dark, at: [side * 0.06, 1.7, 0.16]))
        }
        // Woolly hat with a bobble.
        let hat = ModelEntity(mesh: .generateCylinder(height: 0.16, radius: 0.18), materials: [shirt])
        hat.position = [0, 1.8, 0]
        root.addChild(hat)
        let bobble = ModelEntity(mesh: .generateSphere(radius: 0.07), materials: [TrackFactory.colorMaterial([1, 1, 1], roughness: 0.9)])
        bobble.position = [0, 1.92, 0]
        root.addChild(bobble)

        // Left arm hangs down, right arm holds the axe.
        root.addChild(box([0.11, 0.5, 0.11], 0.04, shirt, at: [-0.29, 1.08, 0]))
        let axeArm = Entity()
        axeArm.position = [0.29, 1.32, 0]
        axeArm.addChild(box([0.11, 0.11, 0.46], 0.04, shirt, at: [0, 0, 0.2]))
        axeArm.addChild(box([0.11, 0.11, 0.11], 0.04, skin, at: [0, 0, 0.45]))
        axeArm.addChild(box([0.05, 0.75, 0.05], 0.02, wood, at: [0, 0.22, 0.47]))
        axeArm.addChild(box([0.03, 0.2, 0.26], 0.01, steel, at: [0, 0.52, 0.58]))
        root.addChild(axeArm)

        // Logs on the back (hidden until carried).
        var logs: [Entity] = []
        for i in 0..<6 {
            let log = ModelEntity(mesh: .generateCylinder(height: 0.8, radius: 0.09), materials: [wood])
            log.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
            log.position = [Float(i % 2) * 0.18 - 0.09, 1.0 + Float(i / 2) * 0.17, -0.27]
            log.isEnabled = false
            root.addChild(log)
            logs.append(log)
        }
        return LumberjackRig(root: root, legs: legs, axeArm: axeArm, logs: logs)
    }

    // MARK: - Trees

    static func tree(rng: inout SeededRandom) -> TreeModel {
        let root = Entity()
        let pivot = Entity()
        root.addChild(pivot)
        let height = rng.float(3.6...5.2)
        let isPalm = rng.float(0...1) < 0.4
        let trunk = ModelEntity(mesh: .generateCylinder(height: height, radius: isPalm ? 0.16 : 0.22), materials: [isPalm ? wood : darkWood])
        trunk.position = [0, height / 2, 0]
        pivot.addChild(trunk)

        var crown = MeshBuilder()
        if isPalm {
            // Long fronds fanning out from the top.
            for i in 0..<7 {
                let angle = Float(i) / 7 * 2 * .pi
                crown.addBox(center: [cos(angle) * 0.9, height - 0.1, sin(angle) * 0.9], size: [1.9, 0.08, 0.5], yaw: -angle)
            }
            crown.addRock(center: [0, height, 0], size: [0.35, 0.3, 0.35], rng: &rng)
        } else {
            for _ in 0..<3 {
                let offset = SIMD3<Float>(rng.float(-0.5...0.5), rng.float(-0.2...0.6), rng.float(-0.5...0.5))
                crown.addRock(center: [0, height, 0] + offset, size: SIMD3(repeating: rng.float(1.0...1.4)), rng: &rng)
            }
        }
        let green: SIMD3<Float> = isPalm ? [0.2, 0.55, 0.15] : [rng.float(0.15...0.25), rng.float(0.42...0.55), 0.12]
        if let entity = crown.makeEntity(material: TrackFactory.colorMaterial(green, roughness: 0.9)) {
            pivot.addChild(entity)
        }
        let stump = ModelEntity(mesh: .generateCylinder(height: 0.35, radius: isPalm ? 0.17 : 0.24), materials: [darkWood])
        stump.position = [0, 0.17, 0]
        stump.isEnabled = false
        root.addChild(stump)
        return TreeModel(root: root, pivot: pivot, stump: stump)
    }

    // MARK: - Boat

    /// A rowing boat about 5 m long whose hull consists of `plankCount` planks.
    static func boat(plankCount: Int) -> BoatModel {
        let root = Entity()
        var planks: [Entity] = []
        let length: Float = 5
        // Bottom first, then the sides from low to high, alternating left and right.
        let bottomCount = max(2, plankCount / 3)
        let sideCount = plankCount - bottomCount
        for i in 0..<bottomCount {
            let x = (Float(i) + 0.5) / Float(bottomCount) * 1.4 - 0.7
            planks.append(box([1.4 / Float(bottomCount) - 0.03, 0.08, length * 0.85], 0.02, wood, at: [x, 0.1, 0]))
        }
        let rows = max(1, (sideCount + 1) / 2)
        for i in 0..<sideCount {
            let side: Float = i % 2 == 0 ? -1 : 1
            let row = Float(i / 2)
            let y = 0.25 + row * (0.6 / Float(rows))
            let plank = box([0.07, 0.6 / Float(rows) - 0.02, length * (0.9 - row * 0.03)], 0.02, i % 4 < 2 ? wood : darkWood,
                            at: [side * (0.78 + row * 0.06), y, 0])
            plank.orientation = simd_quatf(angle: side * 0.15, axis: [0, 0, 1])
            planks.append(plank)
        }
        for plank in planks { root.addChild(plank) }
        // Bow and stern caps are part of the last two side planks' look; the mast and sail come at the end.
        let sail = Entity()
        sail.addChild(box([0.12, 3.4, 0.12], 0.03, darkWood, at: [0, 1.8, 0.4]))
        let cloth = ModelEntity(mesh: .generateBox(size: [0.04, 2.2, 1.8]), materials: [TrackFactory.colorMaterial([0.97, 0.95, 0.88], roughness: 0.8)])
        cloth.position = [0.05, 2.2, -0.5]
        sail.addChild(cloth)
        let stripe = ModelEntity(mesh: .generateBox(size: [0.05, 0.35, 1.8]), materials: [TrackFactory.colorMaterial([0.85, 0.15, 0.1], roughness: 0.7)])
        stripe.position = [0.06, 2.4, -0.5]
        sail.addChild(stripe)
        root.addChild(sail)
        let model = BoatModel(root: root, planks: planks, sail: sail)
        model.show(planksBuilt: 0)
        return model
    }

    // MARK: - Ore and crystals

    /// A grey boulder with shiny metal ore in it.
    static func oreRock(rng: inout SeededRandom) -> TreeModel {
        let root = Entity()
        let pivot = Entity()
        root.addChild(pivot)
        var rock = MeshBuilder()
        rock.addRock(center: [0, 0.6, 0], size: [1.2, 1.1, 1.1], rng: &rng)
        rock.addRock(center: [0.6, 0.4, 0.3], size: [0.6, 0.6, 0.6], rng: &rng)
        if let entity = rock.makeEntity(material: TrackFactory.colorMaterial([0.42, 0.4, 0.38], roughness: 0.9)) { pivot.addChild(entity) }
        var ore = MeshBuilder()
        for _ in 0..<7 {
            let angle = rng.float(0...(2 * .pi))
            ore.addBox(center: [cos(angle) * 0.95, rng.float(0.4...1.3), sin(angle) * 0.95], size: SIMD3(repeating: rng.float(0.2...0.35)), yaw: angle)
        }
        if let entity = ore.makeEntity(material: TrackFactory.colorMaterial([0.85, 0.5, 0.2], roughness: 0.3, metallic: 1)) { pivot.addChild(entity) }
        var rubble = MeshBuilder()
        for _ in 0..<4 {
            rubble.addRock(center: [rng.float(-0.5...0.5), 0.1, rng.float(-0.5...0.5)], size: SIMD3(repeating: 0.25), rng: &rng)
        }
        let stump = rubble.makeEntity(material: TrackFactory.colorMaterial([0.42, 0.4, 0.38], roughness: 0.9)) ?? Entity()
        stump.isEnabled = false
        root.addChild(stump)
        return TreeModel(root: root, pivot: pivot, stump: stump)
    }

    static let energyMaterial = RingVisual.glowing(UIColor(red: 0.2, green: 0.95, blue: 1, alpha: 1), intensity: 1.6)

    /// A cluster of glowing energy crystals.
    static func crystal(rng: inout SeededRandom) -> TreeModel {
        let root = Entity()
        let pivot = Entity()
        root.addChild(pivot)
        var crystals = MeshBuilder()
        for i in 0..<5 {
            let angle = Float(i) / 5 * 2 * .pi + rng.float(0...0.5)
            let height = i == 0 ? 2.2 : rng.float(0.9...1.6)
            let offset: Float = i == 0 ? 0 : 0.35
            let base = SIMD3<Float>(cos(angle) * offset, 0, sin(angle) * offset)
            crystals.addCone(base: base, radius: i == 0 ? 0.32 : 0.2, height: height, segments: 5)
        }
        if let entity = crystals.makeEntity(material: energyMaterial) { pivot.addChild(entity) }
        let stump = ModelEntity(mesh: .generateCylinder(height: 0.2, radius: 0.45), materials: [TrackFactory.colorMaterial([0.2, 0.22, 0.3], roughness: 0.6)])
        stump.position = [0, 0.1, 0]
        stump.isEnabled = false
        root.addChild(stump)
        return TreeModel(root: root, pivot: pivot, stump: stump)
    }

    // MARK: - Steamship, yacht, rocket

    /// A steamship about 7 m long: iron hull plates, then deck, cabin and funnel. Smoke rises when it's done.
    static func steamship(partCount: Int) -> BoatModel {
        let root = Entity()
        let iron = TrackFactory.colorMaterial([0.18, 0.18, 0.2], roughness: 0.45, metallic: 0.8)
        let red = TrackFactory.colorMaterial([0.7, 0.1, 0.08], roughness: 0.6)
        let white = TrackFactory.colorMaterial([0.95, 0.95, 0.93], roughness: 0.6)
        var parts: [Entity] = []
        let hullCount = max(4, partCount - 3)
        for i in 0..<hullCount {
            // Plates from bow to stern, alternating left and right, red below the waterline.
            let side: Float = i % 2 == 0 ? -1 : 1
            let slot = Float(i / 2)
            let slots = Float((hullCount + 1) / 2)
            let z = -3 + (slot + 0.5) / slots * 6
            let plate = box([0.12, 1.1, 6 / slots - 0.05], 0.02, i % 4 < 2 ? iron : red, at: [side * 1.15, 0.45, z])
            parts.append(plate)
        }
        parts.append(box([2.3, 0.12, 6.4], 0.03, wood, at: [0, 0.95, 0]))
        parts.append(box([1.4, 1.0, 2.0], 0.08, white, at: [0, 1.5, -1.2]))
        let funnel = Entity()
        funnel.addChild(ModelEntity(mesh: .generateCylinder(height: 1.6, radius: 0.3), materials: [red]))
        funnel.children.first?.position = [0, 2.6, 0.4]
        let top = ModelEntity(mesh: .generateCylinder(height: 0.3, radius: 0.32), materials: [iron])
        top.position = [0, 3.4, 0.4]
        funnel.addChild(top)
        parts.append(funnel)
        // Extra parts beyond the planned ones go into the hull's bottom.
        while parts.count < partCount {
            parts.insert(box([2.2, 0.1, 6.2], 0.02, iron, at: [0, 0.0, 0]), at: 0)
        }
        for part in parts { root.addChild(part) }
        let smoke = Entity()
        smoke.position = [0, 3.6, 0.4]
        smoke.components.set(smokeEmitter())
        root.addChild(smoke)
        let model = BoatModel(root: root, planks: parts, sail: smoke)
        model.show(planksBuilt: 0)
        return model
    }

    /// A sleek white yacht: hull segments, blue stripe, teak deck, glass cabin; a flag when done.
    static func yacht(partCount: Int) -> BoatModel {
        let root = Entity()
        let white = TrackFactory.colorMaterial([0.97, 0.97, 0.98], roughness: 0.2)
        let blue = TrackFactory.colorMaterial([0.05, 0.25, 0.7], roughness: 0.3)
        var glass = PhysicallyBasedMaterial()
        glass.baseColor = .init(tint: UIColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 1))
        glass.roughness = .init(floatLiteral: 0.05)
        glass.clearcoat = .init(floatLiteral: 1)
        var parts: [Entity] = []
        let hullCount = max(4, partCount - 4)
        for i in 0..<hullCount {
            let side: Float = i % 2 == 0 ? -1 : 1
            let slot = Float(i / 2)
            let slots = Float((hullCount + 1) / 2)
            let z = -3.5 + (slot + 0.5) / slots * 7.5
            // Narrower towards the bow.
            let width = 1.25 - max(0, z - 1.5) * 0.25
            parts.append(box([0.1, 0.9, 7.5 / slots - 0.04], 0.03, white, at: [side * width, 0.4, z]))
        }
        parts.append(box([2.6, 0.12, 0.08], 0.02, blue, at: [0, 0.55, -3.6]))
        parts.append(box([2.3, 0.08, 7.2], 0.02, TrackFactory.colorMaterial([0.6, 0.42, 0.25], roughness: 0.6), at: [0, 0.85, 0]))
        parts.append(box([1.8, 0.9, 3.0], 0.25, glass, at: [0, 1.35, -0.6]))
        parts.append(box([1.6, 0.1, 2.0], 0.05, white, at: [0, 1.85, -0.9]))
        while parts.count < partCount {
            parts.insert(box([2.3, 0.1, 7.0], 0.02, white, at: [0, 0.0, 0]), at: 0)
        }
        for part in parts { root.addChild(part) }
        let flag = Entity()
        flag.addChild(box([0.05, 1.5, 0.05], 0.01, white, at: [0, 2.6, -3.3]))
        flag.addChild(box([0.03, 0.4, 0.6], 0.01, TrackFactory.colorMaterial([0.9, 0.1, 0.1], roughness: 0.6), at: [0, 3.1, -3.65]))
        root.addChild(flag)
        let model = BoatModel(root: root, planks: parts, sail: flag)
        model.show(planksBuilt: 0)
        return model
    }

    /// A rocket standing on its fins: body rings from the bottom up, then window, fins and nose.
    static func rocket(partCount: Int) -> BoatModel {
        let root = Entity()
        let white = TrackFactory.colorMaterial([0.96, 0.96, 0.97], roughness: 0.3, metallic: 0.2)
        let red = TrackFactory.colorMaterial([0.85, 0.1, 0.08], roughness: 0.4)
        var parts: [Entity] = []
        let rings = max(3, partCount - 3)
        let ringHeight: Float = 9 / Float(rings)
        for i in 0..<rings {
            let ring = ModelEntity(mesh: .generateCylinder(height: ringHeight - 0.02, radius: 1.1), materials: [i % 3 == 2 ? red : white])
            ring.position = [0, 1.2 + ringHeight * (Float(i) + 0.5), 0]
            parts.append(ring)
        }
        let window = ModelEntity(mesh: .generateSphere(radius: 0.4), materials: [RingVisual.glowing(UIColor(red: 0.4, green: 0.8, blue: 1, alpha: 1), intensity: 0.8)])
        window.position = [0, 8, 0.95]
        window.scale = [1, 1, 0.4]
        parts.append(window)
        let fins = Entity()
        for i in 0..<3 {
            let angle = Float(i) / 3 * 2 * .pi
            let fin = box([0.15, 2.4, 1.4], 0.04, red, at: [cos(angle) * 1.4, 1.6, sin(angle) * 1.4])
            fin.orientation = simd_quatf(angle: -angle + .pi / 2, axis: [0, 1, 0])
            fins.addChild(fin)
        }
        parts.append(fins)
        let nose = ModelEntity(mesh: .generateCone(height: 2.4, radius: 1.1), materials: [red])
        nose.position = [0, 1.2 + 9 + 1.2, 0]
        parts.append(nose)
        for part in parts { root.addChild(part) }
        let finish = Entity()
        let flame = Entity()
        let outer = ModelEntity(mesh: .generateCone(height: 3.5, radius: 0.9), materials: [RingVisual.glowing(UIColor(red: 1, green: 0.5, blue: 0.1, alpha: 1), intensity: 2.5)])
        outer.orientation = simd_quatf(angle: .pi, axis: [1, 0, 0])
        outer.position = [0, -0.6, 0]
        flame.addChild(outer)
        let inner = ModelEntity(mesh: .generateCone(height: 2.2, radius: 0.5), materials: [RingVisual.glowing(UIColor(red: 1, green: 0.95, blue: 0.5, alpha: 1), intensity: 3)])
        inner.orientation = simd_quatf(angle: .pi, axis: [1, 0, 0])
        inner.position = [0, 0, 0]
        flame.addChild(inner)
        let smoke = Entity()
        smoke.position = [0, -1.5, 0]
        smoke.components.set(smokeEmitter(rate: 300, size: 1.2))
        flame.addChild(smoke)
        flame.position = [0, 0.9, 0]
        flame.isEnabled = false
        root.addChild(flame)
        root.addChild(finish)
        let model = BoatModel(root: root, planks: parts, sail: finish, flame: flame)
        model.show(planksBuilt: 0)
        return model
    }

    private static func smokeEmitter(rate: Float = 25, size: Float = 0.4) -> ParticleEmitterComponent {
        var emitter = ParticleEmitterComponent()
        emitter.emitterShape = .sphere
        emitter.emitterShapeSize = [0.2, 0.2, 0.2]
        emitter.birthDirection = .world
        emitter.emissionDirection = [0, 1, 0]
        emitter.speed = 1.2
        emitter.particlesInheritTransform = false
        emitter.mainEmitter.birthRate = rate
        emitter.mainEmitter.lifeSpan = 3
        emitter.mainEmitter.size = size
        emitter.mainEmitter.sizeMultiplierAtEndOfLifespan = 5
        emitter.mainEmitter.spreadingAngle = 0.3
        emitter.mainEmitter.opacityCurve = .gradualFadeInOut
        emitter.mainEmitter.isLightingEnabled = true
        emitter.mainEmitter.color = .evolving(start: .single(UIColor(white: 0.35, alpha: 0.7)), end: .single(UIColor(white: 0.75, alpha: 0)))
        return emitter
    }

    // MARK: - Moon

    /// Grey moon surface with craters, a black starry sky around it and the Earth hanging in it.
    static func moonScene(center: SIMD3<Float>, radius: Float) -> Entity {
        let root = Entity()
        root.position = center
        var sky = UnlitMaterial(color: .black)
        sky.faceCulling = .front
        let dome = ModelEntity(mesh: .generateSphere(radius: 700), materials: [sky])
        root.addChild(dome)
        var rng = SeededRandom(seed: 1969)
        var stars = MeshBuilder()
        for _ in 0..<600 {
            let direction = normalize(SIMD3<Float>(rng.float(-1...1), rng.float(-0.2...1), rng.float(-1...1)))
            stars.addBox(center: direction * 650, size: SIMD3(repeating: rng.float(0.8...2.2)))
        }
        if let entity = stars.makeEntity(material: UnlitMaterial(color: .white)) { root.addChild(entity) }
        let earth = ModelEntity(mesh: .generateSphere(radius: 60), materials: [RingVisual.glowing(UIColor(red: 0.15, green: 0.4, blue: 0.95, alpha: 1), intensity: 0.6)])
        earth.position = [-150, 180, -450]
        root.addChild(earth)
        var land = MeshBuilder()
        for _ in 0..<8 {
            let direction = normalize(SIMD3<Float>(rng.float(-1...1), rng.float(-1...1), rng.float(0.2...1)))
            land.addRock(center: direction * 52, size: SIMD3(repeating: rng.float(12...20)), rng: &rng)
        }
        if let entity = land.makeEntity(material: RingVisual.glowing(UIColor(red: 0.2, green: 0.7, blue: 0.25, alpha: 1), intensity: 0.5)) {
            entity.position = earth.position
            root.addChild(entity)
        }
        // Craters: dark rings on the ground.
        var craters = MeshBuilder()
        for _ in 0..<18 {
            let angle = rng.float(0...(2 * .pi))
            let d = rng.float(4...(radius * 0.85))
            let r = rng.float(1...3.5)
            craters.addCylinder(base: [cos(angle) * d, 1.5, sin(angle) * d], radius: r, height: 0.12, segments: 16)
        }
        if let entity = craters.makeEntity(material: TrackFactory.colorMaterial([0.35, 0.35, 0.37], roughness: 1)) {
            entity.name = "craters"
            root.addChild(entity)
        }
        return root
    }

    private static func box(_ size: SIMD3<Float>, _ corner: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>) -> ModelEntity {
        let entity = ModelEntity(mesh: .generateBox(size: size, cornerRadius: corner), materials: [material])
        entity.position = position
        return entity
    }
}
