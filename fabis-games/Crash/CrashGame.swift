//
//  CrashGame.swift
//  fabis-games
//
//  The crash test: place obstacles on a 600 m runway, then accelerate a car
//  towards the concrete wall at the end. The car is a rigid body that bounces,
//  spins and flips; every impact dents its body where it hits, bends wheels and
//  knocks parts off – so no two crashes look the same.
//

import Observation
import RealityKit
import SwiftUI

enum CrashObstacleKind: String, CaseIterable, Identifiable {
    case ramp
    case barrels
    case crates
    case hay
    case block
    case cones
    case wreck

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ramp: "Rampe"
        case .barrels: "Fässer"
        case .crates: "Kisten"
        case .hay: "Stroh"
        case .block: "Beton"
        case .cones: "Pylonen"
        case .wreck: "Schrottauto"
        }
    }

    var systemImage: String {
        switch self {
        case .ramp: "arrow.up.forward"
        case .barrels: "cylinder.fill"
        case .crates: "shippingbox.fill"
        case .hay: "circle.circle.fill"
        case .block: "cube.fill"
        case .cones: "cone.fill"
        case .wreck: "car.side.fill"
        }
    }

    var color: Color {
        switch self {
        case .ramp: .yellow
        case .barrels: .blue
        case .crates: .brown
        case .hay: Color(red: 0.95, green: 0.8, blue: 0.3)
        case .block: .gray
        case .cones: .orange
        case .wreck: .red
        }
    }
}

/// One obstacle placed on the runway: `z` along the runway, `x` across it.
struct CrashObstacle: Identifiable, Equatable {
    let id = UUID()
    var kind: CrashObstacleKind
    var z: Float
    var x: Float
}

/// A loose object on the track that can be knocked away.
private final class Prop {
    let entity: Entity
    var position: SIMD3<Float>
    var velocity: SIMD3<Float> = .zero
    var orientation: simd_quatf
    var spin: SIMD3<Float> = .zero
    let mass: Float
    /// Collision spheres in local space.
    let spheres: [(offset: SIMD3<Float>, radius: Float)]
    /// Lies still until something hits it.
    var isAwake = false
    /// How much hitting it dents the car (0 … 1).
    let hardness: Float

    init(entity: Entity, position: SIMD3<Float>, orientation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0]),
         mass: Float, spheres: [(SIMD3<Float>, Float)], hardness: Float) {
        self.entity = entity
        self.position = position
        self.orientation = orientation
        self.mass = mass
        self.spheres = spheres.map { (offset: $0.0, radius: $0.1) }
        self.hardness = hardness
    }

    func sphereCenters() -> [(center: SIMD3<Float>, radius: Float)] {
        spheres.map { (position + orientation.act($0.offset), $0.radius) }
    }
}

/// A part that broke off the car and tumbles across the track.
private struct Debris {
    let entity: Entity
    var velocity: SIMD3<Float>
    var spin: SIMD3<Float>
}

private struct Ramp {
    let z: Float
    let x: Float
    static let width = CrashRampSize.width
    static let length = CrashRampSize.length
    static let height = CrashRampSize.height
}

/// An impact on the car, waiting to be turned into a dent.
private struct Impact {
    let point: SIMD3<Float>
    let normal: SIMD3<Float>
    let speed: Float
    let hardness: Float
}

@Observable
final class CrashGame: DriverInputReceiver {
    enum Phase: Equatable {
        case loading
        case setup
        case driving
        case result
    }

    static let runwayLength: Float = 600
    static let halfWidth: Float = 7
    static let placeableRange: ClosedRange<Float> = 40...585

    let car: CarSpec

    private(set) var phase: Phase = .loading
    private(set) var layout: [CrashObstacle] = []
    var selectedKind: CrashObstacleKind = .ramp
    private(set) var speedKmh = 0
    private(set) var distanceToWall = Int(CrashGame.runwayLength)
    /// 0 … 100.
    private(set) var damage = 0
    private(set) var impactSpeedKmh = 0
    private(set) var coinsEarned = 0
    private(set) var partsLost = 0

    @ObservationIgnored var input = DriverInput()
    var cruiseLevel: Float = 0
    var topSpeedKmh: Float { car.topSpeedKmh }
    @ObservationIgnored var onCoins: ((Int) -> Void)?

    @ObservationIgnored private let root = Entity()
    @ObservationIgnored private let propRoot = Entity()
    @ObservationIgnored private let camera = Entity()
    @ObservationIgnored private let sun = DirectionalLight()
    @ObservationIgnored private var subscription: EventSubscription?
    @ObservationIgnored private var rig: CarRig?
    @ObservationIgnored private var shells: [DeformableMesh] = []
    @ObservationIgnored private var props: [Prop] = []
    @ObservationIgnored private var ramps: [Ramp] = []
    @ObservationIgnored private var debris: [Debris] = []
    @ObservationIgnored private var impacts: [Impact] = []
    @ObservationIgnored private var random = SeededRandom(seed: 1)

    // Rigid body of the car.
    @ObservationIgnored private let size: SIMD3<Float>
    @ObservationIgnored private let mass: Float
    @ObservationIgnored private let inertia: SIMD3<Float>
    @ObservationIgnored private let centerOffset: SIMD3<Float>
    @ObservationIgnored private var center: SIMD3<Float> = .zero
    @ObservationIgnored private var velocity: SIMD3<Float> = .zero
    @ObservationIgnored private var angularVelocity: SIMD3<Float> = .zero
    @ObservationIgnored private var orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
    /// Points on the car's box; the bottom ones roll on the wheels, the corners among them count as wheels.
    @ObservationIgnored private var samplePoints: [(point: SIMD3<Float>, isBottom: Bool, isWheel: Bool)] = []
    @ObservationIgnored private var wheelsOnGround = 0

    /// Any real hit so far (the run can end once the car stands still).
    @ObservationIgnored private var hasCrashed = false
    /// The big moment: wall, heavy obstacle or a flip – slow motion and the side camera.
    @ObservationIgnored private var hasBigCrash = false
    @ObservationIgnored private var speedBeforeStep: Float = 0
    @ObservationIgnored private var fastestSpeed: Float = 0
    @ObservationIgnored private var crashTime: Float = 0
    @ObservationIgnored private var stillTime: Float = 0
    @ObservationIgnored private var slowMotion: Float = 0
    @ObservationIgnored private var damageAmount: Float = 0
    @ObservationIgnored private var glassBroken = false
    @ObservationIgnored private var cameraPosition: SIMD3<Float> = .zero
    @ObservationIgnored private var cameraTarget: SIMD3<Float> = .zero
    @ObservationIgnored private var elapsed: Float = 0
    @ObservationIgnored private var wheelSpin: Float = 0

    init(car: CarSpec) {
        self.car = car
        size = CarFactory.size(of: car.bodyStyle)
        mass = switch car.bodyStyle {
        case .monster: 3000
        case .buggy: 700
        case .suv, .jeep: 1700
        default: 1200
        }
        let (w, h, l) = (size.x, size.y, size.z)
        inertia = [mass / 12 * (h * h + l * l), mass / 12 * (w * w + l * l), mass / 12 * (w * w + h * h)]
        centerOffset = [0, size.y * 0.38, 0]
        // Points on the car's box that can touch the ground, the wall or obstacles.
        for x in [-0.5, 0, 0.5] as [Float] {
            for y in [0, 0.5, 1] as [Float] {
                for z in [-0.5, 0, 0.5] as [Float] where !(x == 0 && y == 0.5 && z == 0) {
                    samplePoints.append(([x * w, y * h, z * l], y == 0, y == 0 && x != 0 && z != 0))
                }
            }
        }
    }

    // MARK: - Setup

    func buildScene(in content: RealityViewCameraContent) async {
        content.add(root)
        root.addChild(await CrashScene.build())
        root.addChild(propRoot)

        camera.components.set(PerspectiveCameraComponent(near: 0.1, far: 2500, fieldOfViewInDegrees: 58))
        content.add(camera)
        sun.light.intensity = 3600
        sun.light.color = UIColor(red: 1, green: 0.97, blue: 0.9, alpha: 1)
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 60, depthBias: 1.5)
        sun.look(at: .zero, from: ProceduralTextures.sunDirection * 100, relativeTo: nil)
        content.add(sun)

        randomize()
        resetCar()
        phase = .setup
        cameraPosition = desiredCameraPosition()
        cameraTarget = desiredCameraTarget()
        subscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.update(dt: Float(event.deltaTime))
        }
    }

    func stop() {
        subscription?.cancel()
        subscription = nil
    }

    // MARK: - Placing obstacles

    func place(z: Float, x: Float) {
        guard phase == .setup else { return }
        let z = min(max(z, Self.placeableRange.lowerBound), Self.placeableRange.upperBound)
        let x = min(max(x, -Self.halfWidth + 1.5), Self.halfWidth - 1.5)
        layout.append(CrashObstacle(kind: selectedKind, z: z, x: x))
        rebuildProps()
    }

    func remove(_ obstacle: CrashObstacle) {
        guard phase == .setup else { return }
        layout.removeAll { $0.id == obstacle.id }
        rebuildProps()
    }

    func clearObstacles() {
        guard phase == .setup else { return }
        layout = []
        rebuildProps()
    }

    /// A surprise arrangement of 5–9 obstacles.
    func randomize() {
        var rng = SeededRandom(seed: UInt64(Date().timeIntervalSince1970 * 1000))
        layout = (0..<Int(rng.float(5...9.99))).map { _ in
            CrashObstacle(kind: CrashObstacleKind.allCases.randomElement(using: &rng) ?? .barrels,
                          z: rng.float(80...560), x: rng.float(-4...4))
        }
        rebuildProps()
    }

    /// Builds the 3D obstacles from the layout (also to put everything back for another run).
    private func rebuildProps() {
        for child in Array(propRoot.children) { child.removeFromParent() }
        props = []
        ramps = []
        var rng = SeededRandom(seed: 77)
        for obstacle in layout {
            let base = SIMD3<Float>(obstacle.x, 0, obstacle.z)
            switch obstacle.kind {
            case .ramp:
                ramps.append(Ramp(z: obstacle.z, x: obstacle.x))
                propRoot.addChild(CrashScene.ramp(at: base))
            case .barrels:
                // A pyramid of oil barrels.
                for (index, offset) in [SIMD3<Float>(-0.65, 0.45, 0), [0, 0.45, 0], [0.65, 0.45, 0], [-0.33, 1.36, 0], [0.33, 1.36, 0], [0, 2.27, 0]].enumerated() {
                    addProp(CrashScene.barrel(color: index % 2 == 0 ? .blue : .red), at: base + offset, mass: 60,
                            spheres: [([0, -0.22, 0], 0.32), ([0, 0.22, 0], 0.32)], hardness: 0.35)
                }
            case .crates:
                for offset in [SIMD3<Float>(-0.55, 0.5, 0), [0.55, 0.5, 0], [0, 1.5, 0]] {
                    addProp(CrashScene.crate(), at: base + offset, mass: 70, spheres: [(.zero, 0.55)], hardness: 0.3)
                }
            case .hay:
                for offset in [SIMD3<Float>(-1.3, 0.7, 0), [1.3, 0.7, 0], [0, 0.7, 1.2]] {
                    addProp(CrashScene.hayBale(), at: base + offset, mass: 250, spheres: [([-0.35, 0, 0], 0.68), ([0.35, 0, 0], 0.68)], hardness: 0.15)
                }
            case .block:
                addProp(CrashScene.concreteBlock(), at: base + [0, 0.55, 0], mass: 4000,
                        spheres: [([-0.8, 0, 0], 0.55), ([0, 0, 0], 0.55), ([0.8, 0, 0], 0.55)], hardness: 1)
            case .cones:
                for i in 0..<5 {
                    addProp(CrashScene.cone(), at: base + [Float(i - 2) * 0.9, 0.3, 0], mass: 4, spheres: [([0, 0, 0], 0.3)], hardness: 0.02)
                }
            case .wreck:
                let wreck = CrashScene.wreck(rng: &rng)
                let carHeight = CarFactory.size(of: .hatchback).y
                addProp(wreck, at: base + [0, carHeight * 0.38, 0], orientation: simd_quatf(angle: .pi / 2, axis: [0, 1, 0]), mass: 1100,
                        spheres: [([0, 0.1, -1.3], 0.75), ([0, 0.1, 0], 0.8), ([0, 0.1, 1.3], 0.75)], hardness: 0.8)
            }
        }
    }

    private func addProp(_ entity: Entity, at position: SIMD3<Float>, orientation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0]),
                         mass: Float, spheres: [(SIMD3<Float>, Float)], hardness: Float) {
        let prop = Prop(entity: entity, position: position, orientation: orientation, mass: mass, spheres: spheres, hardness: hardness)
        entity.position = position
        entity.orientation = orientation
        propRoot.addChild(entity)
        props.append(prop)
    }

    // MARK: - Runs

    func start() {
        guard phase == .setup else { return }
        phase = .driving
    }

    /// Same obstacles, a fresh car.
    func again() {
        resetCar()
        rebuildProps()
        phase = .driving
    }

    /// Back to placing obstacles.
    func editObstacles() {
        resetCar()
        rebuildProps()
        phase = .setup
    }

    private func resetCar() {
        rig?.root.removeFromParent()
        for piece in debris { piece.entity.removeFromParent() }
        debris = []
        impacts = []
        let rig = CarFactory.build(car, dustColor: UIColor(white: 0.55, alpha: 1))
        root.addChild(rig.root)
        self.rig = rig
        // Swap the body and cabin for versions that can be dented.
        shells = [CarFactory.shellName, CarFactory.cabinName].compactMap { name in
            guard let entity = rig.body.findEntity(named: name) as? ModelEntity else { return nil }
            let bounds = entity.visualBounds(relativeTo: entity)
            return DeformableMesh(replacing: entity, size: bounds.extents, corner: name == CarFactory.shellName ? 0.16 : 0.14)
        }
        orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
        center = [0, 0, 6] + centerOffset
        velocity = .zero
        angularVelocity = .zero
        input = DriverInput()
        cruiseLevel = 0
        hasCrashed = false
        hasBigCrash = false
        fastestSpeed = 0
        crashTime = 0
        stillTime = 0
        slowMotion = 0
        damageAmount = 0
        damage = 0
        impactSpeedKmh = 0
        partsLost = 0
        glassBroken = false
        random = SeededRandom(seed: UInt64(Date().timeIntervalSince1970 * 1000) & 0xFFFFFF)
        updateCarEntity()
    }

    // MARK: - Frame update

    private func update(dt rawDt: Float) {
        var dt = min(rawDt, 1 / 30)
        elapsed += rawDt
        if slowMotion > 0 {
            // Slow motion right after a big hit.
            slowMotion -= rawDt
            dt *= 0.3
        }
        if phase == .driving || phase == .result {
            var active = phase == .driving ? input : DriverInput()
            active.cruise = phase == .driving ? cruiseLevel : 0
            if active.brake, cruiseLevel != 0 { cruiseLevel = 0 }
            let steps = 4
            for _ in 0..<steps {
                step(dt: dt / Float(steps), input: active)
            }
            applyImpacts()
            updateDebris(dt: dt)
            wheelSpin += dot(velocity, forward) * dt / (rig?.wheelRadius ?? 0.35)
            checkForEnd(dt: rawDt)

            let kmh = Int((length(velocity) * 3.6).rounded())
            if kmh != speedKmh { speedKmh = kmh }
            let toWall = max(0, Int((Self.runwayLength - center.z).rounded()))
            if toWall != distanceToWall { distanceToWall = toWall }
        }
        updateCarEntity()
        updateCamera(dt: rawDt)
    }

    private var up: SIMD3<Float> { orientation.act([0, 1, 0]) }
    private var forward: SIMD3<Float> { orientation.act([0, 0, 1]) }
    private var rootPosition: SIMD3<Float> { center - orientation.act(centerOffset) }

    private func applyInverseInertia(_ v: SIMD3<Float>) -> SIMD3<Float> {
        let local = orientation.inverse.act(v)
        return orientation.act(local / inertia)
    }

    private func step(dt: Float, input: DriverInput) {
        speedBeforeStep = length(velocity)
        fastestSpeed = max(fastestSpeed, speedBeforeStep)
        // Engine and brakes, only with the wheels on the ground.
        velocity.y -= 9.81 * dt
        // After the big crash the engine is broken.
        if wheelsOnGround >= 2, up.y > 0.6, !hasBigCrash {
            // Like holding the steering wheel straight: the car turns back towards the middle of the wall.
            // The tyres resist any yaw torque, so turn the car (and its motion) directly.
            let yaw = atan2(forward.x, forward.z)
            let wanted = min(max(-center.x * 0.03, -0.12), 0.12)
            let turn = simd_quatf(angle: (wanted - yaw) * min(1, 2 * dt), axis: [0, 1, 0])
            orientation = simd_normalize(turn * orientation)
            velocity = turn.act(velocity)
            angularVelocity.y *= max(0, 1 - 6 * dt)
            var direction = forward
            direction.y = 0
            if length(direction) > 0.01 { direction = normalize(direction) }
            let along = dot(velocity, direction)
            let top = car.topSpeed
            let throttle = input.throttle || (input.cruise > 0 && along < input.cruise * top - 0.3)
            if throttle, along < top {
                let ratio = max(along, 0) / top
                velocity += direction * car.acceleration * (1 - ratio * ratio) * dt
            }
            if input.brake, along > 0 {
                velocity -= direction * min(along, 11 * dt)
            }
            velocity -= direction * along * 0.01 * dt
        }
        angularVelocity *= max(0, 1 - 0.15 * dt)

        center += velocity * dt
        let spin = simd_quatf(real: 0, imag: angularVelocity * 0.5 * dt) * orientation
        orientation = simd_normalize(simd_quatf(vector: orientation.vector + spin.vector))

        resolveGround()
        resolveWall()
        if !props.isEmpty { stepProps(dt: dt) }
    }

    /// Ground under a point: flat runway, or a ramp.
    private func groundHeight(x: Float, z: Float) -> (height: Float, normal: SIMD3<Float>) {
        for ramp in ramps where abs(x - ramp.x) < Ramp.width / 2 && z >= ramp.z && z <= ramp.z + Ramp.length {
            let slope = Ramp.height / Ramp.length
            return ((z - ramp.z) * slope, normalize(SIMD3(0, 1, -slope)))
        }
        return (0, [0, 1, 0])
    }

    private func resolveGround() {
        let root = rootPosition
        var deepest: Float = 0
        var deepestNormal = SIMD3<Float>(0, 1, 0)
        var wheels = 0
        for sample in samplePoints {
            let world = root + orientation.act(sample.point)
            let ground = groundHeight(x: world.x, z: world.z)
            let penetration = ground.height - world.y
            guard penetration > 0 else { continue }
            if sample.isWheel { wheels += 1 }
            if penetration > deepest {
                deepest = penetration
                deepestNormal = ground.normal
            }
            // Wheels roll along the car but grip sideways; the body scrapes in every direction.
            // After the big crash the bent wheels hardly roll any more.
            let rolling = sample.isBottom && up.y > 0.5 && !hasBigCrash
            collide(at: world, normal: ground.normal, restitution: 0.15, friction: rolling ? 0.9 : 0.55,
                    lateralOnly: rolling, otherInverseMass: 0, hardness: rolling ? 0 : 0.5)
        }
        wheelsOnGround = wheels
        if deepest > 0 { center += deepestNormal * deepest * 0.8 }
    }

    private func resolveWall() {
        let root = rootPosition
        var deepest: Float = 0
        for sample in samplePoints {
            let world = root + orientation.act(sample.point)
            let penetration = world.z - Self.runwayLength
            guard penetration > 0, abs(world.x) < 15, world.y < 4.5 else { continue }
            deepest = max(deepest, penetration)
            collide(at: world, normal: [0, 0, -1], restitution: 0.12, friction: 0.5, lateralOnly: false, otherInverseMass: 0, hardness: 1)
        }
        if deepest > 0 { center.z -= deepest * 0.8 }
    }

    /// Impulse between the car and a fixed or moving object at `point`.
    /// `normal` points away from the other object into the car. Returns the impulse.
    @discardableResult
    private func collide(at point: SIMD3<Float>, normal: SIMD3<Float>, restitution: Float, friction: Float, lateralOnly: Bool,
                         otherInverseMass: Float, otherVelocity: SIMD3<Float> = .zero, hardness: Float) -> Float {
        let r = point - center
        let pointVelocity = velocity + cross(angularVelocity, r) - otherVelocity
        let approach = dot(pointVelocity, normal)
        guard approach < 0 else { return 0 }
        let k = 1 / mass + otherInverseMass + dot(normal, cross(applyInverseInertia(cross(r, normal)), r))
        let j = -(1 + restitution) * approach / k
        applyImpulse(normal * j, at: r)

        // Friction against sliding.
        let after = velocity + cross(angularVelocity, r) - otherVelocity
        var tangent = after - normal * dot(after, normal)
        if lateralOnly {
            let right = orientation.act([1, 0, 0])
            tangent = right * dot(tangent, right)
        }
        let slide = length(tangent)
        if slide > 0.001 {
            let direction = tangent / slide
            let kt = 1 / mass + otherInverseMass + dot(direction, cross(applyInverseInertia(cross(r, direction)), r))
            let jt = min(slide / kt, friction * j)
            applyImpulse(-direction * jt, at: r)
        }

        // Hard hits leave dents.
        if hardness > 0, -approach > 3 {
            let local = orientation.inverse.act(point - rootPosition)
            impacts.append(Impact(point: local, normal: orientation.inverse.act(normal), speed: -approach, hardness: hardness))
            registerCrash(speed: -approach, hardness: hardness)
        }
        return j
    }

    private func applyImpulse(_ impulse: SIMD3<Float>, at r: SIMD3<Float>) {
        velocity += impulse / mass
        angularVelocity += applyInverseInertia(cross(r, impulse))
    }

    private func registerCrash(speed: Float, hardness: Float) {
        guard speed * hardness > 2 else { return }
        hasCrashed = true
        // Wall (hardness 1), heavy obstacles at speed, or landing on the roof.
        if !hasBigCrash, (hardness >= 0.8 && speed * hardness > 9) || up.y < 0.3 {
            hasBigCrash = true
            crashTime = 0
            impactSpeedKmh = Int((speedBeforeStep * 3.6).rounded())
            slowMotion = 1.6
        }
    }

    // MARK: - Obstacles

    private func stepProps(dt: Float) {
        let root = rootPosition
        let inverse = orientation.inverse
        let half = SIMD3<Float>(size.x / 2, size.y, size.z / 2)

        for prop in props {
            if prop.isAwake {
                prop.velocity.y -= 9.81 * dt
                prop.position += prop.velocity * dt
                let spinAngle = length(prop.spin) * dt
                if spinAngle > 0.0001 {
                    prop.orientation = simd_normalize(simd_quatf(angle: spinAngle, axis: normalize(prop.spin)) * prop.orientation)
                }
                // Bounce on the ground.
                for sphere in prop.sphereCenters() {
                    let ground = groundHeight(x: sphere.center.x, z: sphere.center.z).height
                    let penetration = ground + sphere.radius - sphere.center.y
                    if penetration > 0 {
                        prop.position.y += penetration
                        if prop.velocity.y < 0 { prop.velocity.y *= -0.3 }
                        prop.velocity.x *= max(0, 1 - 2.5 * dt)
                        prop.velocity.z *= max(0, 1 - 2.5 * dt)
                        prop.spin *= max(0, 1 - 2.5 * dt)
                    }
                }
            }

            // The car against the obstacle's spheres.
            for sphere in prop.sphereCenters() {
                let local = inverse.act(sphere.center - root)
                let closest = simd_clamp(local, [-half.x, 0, -half.z], [half.x, half.y, half.z])
                var offset = local - closest
                var distance = length(offset)
                if distance < 0.0001 {
                    // The center is inside the car: push out the shortest way.
                    offset = local - SIMD3(0, half.y / 2, 0)
                    distance = 0.0001
                }
                guard distance < sphere.radius else { continue }
                let normal = orientation.act(-offset / max(length(offset), 0.0001))
                let contact = root + orientation.act(closest)
                prop.isAwake = true
                let j = collide(at: contact, normal: normal, restitution: 0.25, friction: 0.4, lateralOnly: false,
                                otherInverseMass: 1 / prop.mass, otherVelocity: prop.velocity, hardness: prop.hardness)
                prop.velocity -= normal * j / prop.mass
                if j > 0 {
                    prop.spin += SIMD3(random.float(-1...1), random.float(-1...1), random.float(-1...1)) * min(j / prop.mass, 12)
                }
                // Separate them, mostly by moving the lighter one.
                let overlap = sphere.radius - distance
                let share = mass / (mass + prop.mass)
                prop.position -= normal * overlap * share
                center += normal * overlap * (1 - share)
            }
        }

        // Obstacles knock each other over.
        for a in props.indices {
            for b in (a + 1)..<props.count where props[a].isAwake || props[b].isAwake {
                let first = props[a], second = props[b]
                guard distance_squared(first.position, second.position) < 16 else { continue }
                for s1 in first.sphereCenters() {
                    for s2 in second.sphereCenters() {
                        let offset = s2.center - s1.center
                        let d = length(offset)
                        let minimum = s1.radius + s2.radius
                        guard d < minimum, d > 0.0001 else { continue }
                        let n = offset / d
                        let relative = dot(second.velocity - first.velocity, n)
                        let total = first.mass + second.mass
                        if relative < 0 {
                            let j = -1.3 * relative / (1 / first.mass + 1 / second.mass)
                            first.velocity -= n * j / first.mass
                            second.velocity += n * j / second.mass
                            if abs(relative) > 1 { first.isAwake = true; second.isAwake = true }
                        }
                        if first.isAwake { first.position -= n * (minimum - d) * second.mass / total }
                        if second.isAwake { second.position += n * (minimum - d) * first.mass / total }
                    }
                }
            }
        }
        for prop in props where prop.isAwake {
            prop.entity.position = prop.position
            prop.entity.orientation = prop.orientation
        }
    }

    // MARK: - Damage

    /// Turns this frame's impacts into dents, bent wheels and lost parts.
    private func applyImpacts() {
        guard let rig, !impacts.isEmpty else { return }
        // The strongest few hits of the frame are enough.
        let strongest = impacts.sorted { $0.speed * $0.hardness > $1.speed * $1.hardness }.prefix(6)
        impacts = []
        for impact in strongest {
            // Light things (barrels, crates, hay) only leave small dents.
            let depth = min(impact.speed * 0.045 * impact.hardness, impact.hardness < 0.5 ? 0.18 : 0.85)
            guard depth > 0.02 else { continue }
            let radius = min(0.55 + impact.speed * 0.035, 1.5)
            damageAmount += depth * radius * 0.6 * (impact.hardness < 0.5 ? 0.35 : 1)
            for shell in shells {
                let local = impact.point - shell.entity.position(relativeTo: rig.root)
                shell.dent(at: local, direction: impact.normal, depth: depth, radius: radius, rng: &random)
            }
            if !glassBroken, damageAmount > 1.2 {
                glassBroken = true
                rig.body.findEntity(named: CarFactory.cabinName).flatMap { $0 as? ModelEntity }?.model?.materials = [crackedGlass()]
            }
            hitSmallParts(rig: rig, impact: impact, depth: depth, radius: radius)
            hitWheels(rig: rig, impact: impact, depth: depth, radius: radius)
        }
        for shell in shells { shell.flush() }
        let percent = min(100, Int((damageAmount * 55).rounded()))
        if percent != damage { damage = percent }
    }

    /// Bumpers, lights, mirrors and spoilers get pushed in or fly off.
    private func hitSmallParts(rig: CarRig, impact: Impact, depth: Float, radius: Float) {
        for part in Array(rig.body.children) where part.name != CarFactory.shellName && part.name != CarFactory.cabinName {
            let d = distance(part.position, impact.point)
            guard d < radius * 1.3 else { continue }
            let falloff = 1 - d / (radius * 1.3)
            let push = depth * falloff
            if push > 0.2, random.float(0...1) < 0.7 {
                // Broken off: it tumbles away.
                let world = part.position(relativeTo: nil)
                let worldOrientation = part.orientation(relativeTo: nil)
                part.removeFromParent()
                root.addChild(part)
                part.position = world
                part.orientation = worldOrientation
                let away = orientation.act(-impact.normal) * random.float(2...6)
                debris.append(Debris(entity: part, velocity: velocity * 0.6 + away + [0, random.float(2...6), 0],
                                     spin: SIMD3(random.float(-9...9), random.float(-9...9), random.float(-9...9))))
                partsLost += 1
            } else {
                part.position += impact.normal * push * 0.8
                part.orientation = simd_quatf(angle: random.float(-0.4...0.4) * falloff, axis: normalize(SIMD3(random.float(-1...1), random.float(-1...1), random.float(-1...1)) + [0, 0.01, 0])) * part.orientation
            }
        }
    }

    /// Wheels near the hit get bent; a really hard hit rips one off.
    private func hitWheels(rig: CarRig, impact: Impact, depth: Float, radius: Float) {
        for spinner in rig.wheelSpinners {
            guard let pivot = spinner.parent, pivot.parent === rig.root else { continue }
            let d = distance(pivot.position, impact.point)
            guard d < radius * 1.2 else { continue }
            let falloff = 1 - d / (radius * 1.2)
            if depth * falloff > 0.38 {
                let world = pivot.position(relativeTo: nil)
                pivot.removeFromParent()
                root.addChild(pivot)
                pivot.position = world
                debris.append(Debris(entity: pivot, velocity: velocity * 0.8 + [random.float(-4...4), random.float(1...4), random.float(-2...2)],
                                     spin: [random.float(-12...12), 0, random.float(-3...3)]))
                partsLost += 1
            } else {
                let camber = simd_quatf(angle: random.float(0.15...0.5) * falloff * (pivot.position.x > 0 ? 1 : -1), axis: [0, 0, 1])
                pivot.orientation = camber * pivot.orientation
            }
        }
    }

    private func crackedGlass() -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: UIColor(red: 0.55, green: 0.6, blue: 0.62, alpha: 1))
        material.roughness = .init(floatLiteral: 0.65)
        material.metallic = .init(floatLiteral: 0.3)
        return material
    }

    private func updateDebris(dt: Float) {
        for index in debris.indices {
            var piece = debris[index]
            piece.velocity.y -= 9.81 * dt
            var position = piece.entity.position + piece.velocity * dt
            let ground = groundHeight(x: position.x, z: position.z).height + 0.1
            if position.y < ground {
                position.y = ground
                piece.velocity = SIMD3(piece.velocity.x * 0.7, -piece.velocity.y * 0.3, piece.velocity.z * 0.7)
                piece.spin *= 0.7
            }
            if position.z > Self.runwayLength - 0.2 {
                position.z = Self.runwayLength - 0.2
                piece.velocity.z = -abs(piece.velocity.z) * 0.3
            }
            piece.entity.position = position
            let angle = length(piece.spin) * dt
            if angle > 0.0001 {
                piece.entity.orientation = simd_quatf(angle: angle, axis: normalize(piece.spin)) * piece.entity.orientation
            }
            debris[index] = piece
        }
    }

    /// The run is over once the car has crashed and come to rest.
    private func checkForEnd(dt: Float) {
        guard phase == .driving, hasCrashed else { return }
        if hasBigCrash { crashTime += dt }
        if length(velocity) < 0.6 && length(angularVelocity) < 0.6 {
            stillTime += dt
        } else {
            stillTime = 0
        }
        if stillTime > (hasBigCrash ? 1.2 : 2.5) || crashTime > 10 || abs(center.x) > 80 {
            if impactSpeedKmh == 0 { impactSpeedKmh = Int((fastestSpeed * 3.6).rounded()) }
            phase = .result
            let bonus = min(20, damage / 5 + partsLost)
            coinsEarned = bonus
            if bonus > 0 { onCoins?(bonus) }
        }
    }

    // MARK: - Visuals

    private func updateCarEntity() {
        guard let rig else { return }
        rig.root.position = rootPosition
        rig.root.orientation = orientation
        // Wheels turn with the speed along the car.
        for spinner in rig.wheelSpinners where spinner.parent?.parent === rig.root {
            spinner.orientation = simd_quatf(angle: wheelSpin, axis: [1, 0, 0])
        }
    }

    private func desiredCameraTarget() -> SIMD3<Float> {
        switch phase {
        case .setup, .loading: [0, 0, 220]
        default: center + [0, 0.5, 0]
        }
    }

    private func desiredCameraPosition() -> SIMD3<Float> {
        switch phase {
        case .setup, .loading:
            return [-38, 70, -70]
        case .driving where !hasBigCrash:
            return center + [0, 3.2, -9.5]
        default:
            // After the crash: from the side, slowly circling.
            let angle = crashTime * 0.25 + 0.6
            return center + [cos(angle) * 9, 3.5, -sin(angle) * 9]
        }
    }

    private func updateCamera(dt: Float) {
        let desired = desiredCameraPosition()
        let target = desiredCameraTarget()
        let follow: Float = phase == .driving && !hasBigCrash ? 12 : 3
        cameraPosition = simd_mix(cameraPosition, desired, SIMD3(repeating: 1 - exp(-follow * dt)))
        cameraTarget = simd_mix(cameraTarget, target, SIMD3(repeating: 1 - exp(-follow * dt)))
        // Keep the camera above the ground.
        cameraPosition.y = max(cameraPosition.y, 1)
        camera.look(at: cameraTarget, from: cameraPosition, relativeTo: nil)
    }
}
