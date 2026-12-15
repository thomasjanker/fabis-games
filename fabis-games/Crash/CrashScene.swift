//
//  CrashScene.swift
//  fabis-games
//
//  The crash test site: a 600 m runway ending at a concrete wall, plus the
//  obstacles that can be placed on it.
//

import RealityKit
import UIKit

enum CrashScene {
    static func build() async -> Entity {
        let root = Entity()
        let length = CrashGame.runwayLength
        let half = CrashGame.halfWidth

        // Grass all around and the asphalt runway.
        let grass = await ProceduralTextures.texturedMaterial(ProceduralTextures.groundImage(for: .forest), roughness: 0.95)
        var field = MeshBuilder()
        field.addQuad([-400, -0.02, -200], [400, -0.02, -200], [400, -0.02, 900], [-400, -0.02, 900], normal: [0, 1, 0],
                      uvs: [[0, 0], [100, 0], [100, 137], [0, 137]])
        if let entity = field.makeEntity(material: grass) { root.addChild(entity) }
        let asphalt = TrackFactory.colorMaterial([0.2, 0.2, 0.22], roughness: 0.85)
        let runway = ModelEntity(mesh: .generateBox(size: [half * 2, 0.04, length + 40]), materials: [asphalt])
        runway.position = [0, 0, length / 2 - 10]
        root.addChild(runway)

        // White edge lines, a dashed middle line and posts every 25 m.
        var white = MeshBuilder()
        var yellow = MeshBuilder()
        var black = MeshBuilder()
        for side: Float in [-1, 1] {
            white.addBox(center: [side * (half - 0.3), 0.025, length / 2 - 10], size: [0.2, 0.01, length + 40])
        }
        for z in stride(from: Float(0), to: length, by: 8) {
            white.addBox(center: [0, 0.025, z + 2], size: [0.15, 0.01, 4])
        }
        for z in stride(from: Float(0), through: length - 10, by: 25) {
            for side: Float in [-1, 1] {
                let x = side * (half + 1)
                yellow.addBox(center: [x, 0.5, z], size: [0.2, 1, 0.2])
                black.addBox(center: [x, 0.85, z], size: [0.21, 0.2, 0.21])
            }
        }

        // The wall: concrete with yellow and black warning stripes.
        let concrete = TrackFactory.colorMaterial([0.62, 0.61, 0.58], roughness: 0.9)
        let wall = ModelEntity(mesh: .generateBox(size: [30, 4.5, 2]), materials: [concrete])
        wall.position = [0, 2.25, length + 1]
        root.addChild(wall)
        for i in 0..<15 {
            let x = -14 + Float(i) * 2
            if i.isMultiple(of: 2) {
                yellow.addBox(center: [x + 1, 1.1, length - 0.02], size: [2, 1.2, 0.05])
            } else {
                black.addBox(center: [x + 1, 1.1, length - 0.02], size: [2, 1.2, 0.05])
            }
        }
        if let entity = white.makeEntity(material: TrackFactory.colorMaterial([0.95, 0.95, 0.95], roughness: 0.6)) { root.addChild(entity) }
        if let entity = yellow.makeEntity(material: TrackFactory.colorMaterial([1, 0.8, 0.05], roughness: 0.5)) { root.addChild(entity) }
        if let entity = black.makeEntity(material: TrackFactory.colorMaterial([0.06, 0.06, 0.06], roughness: 0.5)) { root.addChild(entity) }

        root.addChild(text("CRASHTEST", size: 1.6, color: .white, at: [0, 3.2, length - 0.05], facingBack: true))
        // Boards showing the distance to the wall.
        for meters in stride(from: 500, through: 100, by: -100) {
            let z = length - Float(meters)
            for side: Float in [-1, 1] {
                let board = ModelEntity(mesh: .generateBox(size: [2.2, 1.1, 0.1]), materials: [TrackFactory.colorMaterial([0.1, 0.25, 0.7], roughness: 0.5)])
                board.position = [side * (half + 2.5), 2.2, z]
                root.addChild(board)
                let pole = ModelEntity(mesh: .generateBox(size: [0.12, 1.8, 0.12]), materials: [TrackFactory.colorMaterial([0.7, 0.7, 0.7], roughness: 0.4, metallic: 0.8)])
                pole.position = [side * (half + 2.5), 0.9, z + 0.06]
                root.addChild(pole)
                root.addChild(text("\(meters) m", size: 0.6, color: .white, at: [side * (half + 2.5), 2.2, z - 0.06], facingBack: true))
            }
        }
        return root
    }

    /// White text facing the car (towards −Z).
    private static func text(_ string: String, size: CGFloat, color: UIColor, at position: SIMD3<Float>, facingBack: Bool) -> Entity {
        let mesh = MeshResource.generateText(string, extrusionDepth: 0.02, font: .systemFont(ofSize: size, weight: .heavy),
                                             containerFrame: .zero, alignment: .center, lineBreakMode: .byClipping)
        let label = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: color)])
        label.position = -mesh.bounds.center
        let holder = Entity()
        holder.position = position
        if facingBack { holder.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0]) }
        holder.addChild(label)
        return holder
    }

    // MARK: - Obstacles

    /// A wooden ramp rising towards the wall, with yellow-black sides.
    static func ramp(at base: SIMD3<Float>) -> Entity {
        let w = CrashRampSize.width, l = CrashRampSize.length, h = CrashRampSize.height
        var top = MeshBuilder()
        var sides = MeshBuilder()
        let x0 = base.x - w / 2, x1 = base.x + w / 2
        let z0 = base.z, z1 = base.z + l
        let a = SIMD3<Float>(x0, 0.03, z0), b = SIMD3<Float>(x1, 0.03, z0)
        let c = SIMD3<Float>(x1, h, z1), d = SIMD3<Float>(x0, h, z1)
        top.addQuad(a, b, c, d, normal: normalize(SIMD3(0, 1, -h / l)))
        sides.addQuad([x0, 0, z1], [x1, 0, z1], c, d, normal: [0, 0, 1])
        sides.addQuad(a, d, [x0, 0, z1], [x0, 0, z0], normal: [-1, 0, 0])
        sides.addQuad(b, [x1, 0, z0], [x1, 0, z1], c, normal: [1, 0, 0])
        let root = Entity()
        if let entity = top.makeEntity(material: TrackFactory.colorMaterial([0.6, 0.42, 0.25], roughness: 0.8)) { root.addChild(entity) }
        if let entity = sides.makeEntity(material: TrackFactory.colorMaterial([1, 0.8, 0.05], roughness: 0.5)) { root.addChild(entity) }
        return root
    }

    static func barrel(color: UIColor) -> Entity {
        let root = Entity()
        var paint = PhysicallyBasedMaterial()
        paint.baseColor = .init(tint: color)
        paint.roughness = .init(floatLiteral: 0.4)
        paint.metallic = .init(floatLiteral: 0.5)
        root.addChild(ModelEntity(mesh: .generateCylinder(height: 0.9, radius: 0.3), materials: [paint]))
        for y: Float in [-0.25, 0.25] {
            let ring = ModelEntity(mesh: .generateCylinder(height: 0.04, radius: 0.31), materials: [TrackFactory.colorMaterial([0.15, 0.15, 0.15], roughness: 0.5)])
            ring.position = [0, y, 0]
            root.addChild(ring)
        }
        return root
    }

    static func crate() -> Entity {
        let root = Entity()
        root.addChild(ModelEntity(mesh: .generateBox(size: [1, 1, 1], cornerRadius: 0.03), materials: [IslandModels.wood]))
        for y: Float in [-0.35, 0.35] {
            root.addChild({
                let slat = ModelEntity(mesh: .generateBox(size: [1.02, 0.12, 1.02]), materials: [IslandModels.darkWood])
                slat.position = [0, y, 0]
                return slat
            }())
        }
        return root
    }

    static func hayBale() -> Entity {
        let bale = ModelEntity(mesh: .generateCylinder(height: 1.3, radius: 0.7), materials: [TrackFactory.colorMaterial([0.9, 0.78, 0.4], roughness: 1)])
        bale.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
        let root = Entity()
        root.addChild(bale)
        return root
    }

    static func concreteBlock() -> Entity {
        let root = Entity()
        root.addChild(ModelEntity(mesh: .generateBox(size: [2.4, 1.1, 1.1], cornerRadius: 0.05), materials: [TrackFactory.colorMaterial([0.65, 0.64, 0.6], roughness: 0.95)]))
        for x: Float in [-0.8, 0, 0.8] {
            let stripe = ModelEntity(mesh: .generateBox(size: [0.35, 0.6, 1.12]), materials: [TrackFactory.colorMaterial([1, 0.75, 0.05], roughness: 0.5)])
            stripe.position = [x, 0, 0]
            root.addChild(stripe)
        }
        return root
    }

    static func cone() -> Entity {
        let root = Entity()
        let cone = ModelEntity(mesh: .generateCone(height: 0.7, radius: 0.22), materials: [TrackFactory.colorMaterial([1, 0.4, 0.05], roughness: 0.6)])
        cone.position = [0, 0.05, 0]
        root.addChild(cone)
        let foot = ModelEntity(mesh: .generateBox(size: [0.45, 0.05, 0.45]), materials: [TrackFactory.colorMaterial([0.1, 0.1, 0.1], roughness: 0.7)])
        foot.position = [0, -0.28, 0]
        root.addChild(foot)
        return root
    }

    /// An old rusty car parked on the runway.
    static func wreck(rng: inout SeededRandom) -> Entity {
        let base = CarSpec.all[Int(rng.float(0...2.99))]
        let rust = UIColor(red: CGFloat(rng.float(0.45...0.6)), green: CGFloat(rng.float(0.3...0.4)), blue: 0.25, alpha: 1)
        let spec = CarSpec(id: "wreck", name: "Schrottauto", tagline: "", bodyStyle: base.bodyStyle, paint: rust, stripe: UIColor(white: 0.3, alpha: 1),
                           number: 0, topSpeedKmh: 100, acceleration: 5, grip: 4, steering: 1, offroad: 0.5, price: 0)
        let rig = CarFactory.build(spec)
        let holder = Entity()
        // The rigid body's center is about 38 % up the car.
        rig.root.position = [0, -CarFactory.size(of: base.bodyStyle).y * 0.38, 0]
        holder.addChild(rig.root)
        return holder
    }
}

/// Size of the crash test ramps (shared by the physics and the model).
enum CrashRampSize {
    static let width: Float = 4.5
    static let length: Float = 7
    static let height: Float = 1.8
}
