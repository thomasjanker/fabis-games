//
//  SnowboardGame.swift
//  fabis-games
//
//  A run down a snowy mountain. Ramps launch the rider; every ramp jump earns coins.
//  The slope runs along +Z (downhill), the rider steers left and right.
//

import Observation
import RealityKit
import SwiftUI

/// The shape of the run and its ramps.
struct SnowboardCourse {
    struct Ramp {
        let x: Float
        /// Distance down the slope where the ramp starts.
        let z: Float
        static let length: Float = 7
        static let width: Float = 6
        static let height: Float = 1.8
    }

    static let length: Float = 1500
    static let halfWidth: Float = 22
    /// Steepness: height lost per meter downhill.
    static let slope: Float = 0.24

    let ramps: [Ramp]

    init(seed: UInt64 = 314) {
        var rng = SeededRandom(seed: seed)
        var ramps: [Ramp] = []
        var z: Float = 110
        let lanes: [Float] = [0, -10, 9, -4, 12, -13, 5]
        var index = 0
        while z < Self.length - 120 {
            ramps.append(Ramp(x: lanes[index % lanes.count] + rng.float(-2...2), z: z))
            z += rng.float(80...110)
            index += 1
        }
        self.ramps = ramps
    }

    /// Height of the snow (without ramps): downhill slope, gentle rolls and a valley shape.
    static func snowHeight(x: Float, z: Float) -> Float {
        // Gentle valley sides that level off further out.
        let valley = min(max(abs(x) - halfWidth + 4, 0), 70)
        return -z * slope + sin(z / 55) * 1.2 + pow(valley, 1.3) * 0.3
    }

    /// Height including ramps, plus which ramp (if any) the point is on.
    func groundHeight(x: Float, z: Float) -> (height: Float, ramp: Int?) {
        let base = Self.snowHeight(x: x, z: z)
        for (index, ramp) in ramps.enumerated() {
            let along = z - ramp.z
            if along >= 0, along <= Ramp.length, abs(x - ramp.x) <= Ramp.width / 2 {
                return (base + along / Ramp.length * Ramp.height, index)
            }
        }
        return (base, nil)
    }
}

@Observable
final class SnowboardGame {
    enum Phase: Equatable {
        case loading
        case countdown(Int)
        case riding
        case finished
    }

    struct Banner: Equatable {
        let id = UUID()
        let text: String
    }

    static let coinsPerRamp = 10
    /// The rocket backpack can be bought once in the menu.
    static let rocketItemID = "snowboard.rocket"
    static let rocketPrice = 500
    static let rocketDuration: Float = 2.5
    static let rocketRecharge: Float = 6

    let hasRocket: Bool
    /// 0 … 1, how far the rocket has recharged.
    private(set) var rocketCharge: Float = 1
    private(set) var isRocketBurning = false

    private(set) var phase: Phase = .loading
    private(set) var rampsJumped = 0
    private(set) var coinsEarned = 0
    private(set) var speedKmh = 0
    private(set) var displayTime: Double = 0
    private(set) var banner: Banner?

    var rampsTotal: Int { course.ramps.count }

    /// -1 … 1 from the arrow buttons or tilting.
    @ObservationIgnored var steering: Float = 0
    @ObservationIgnored var steeringProvider: (() -> Float?)?
    @ObservationIgnored var onCoins: ((Int) -> Void)?

    @ObservationIgnored private let course = SnowboardCourse()
    @ObservationIgnored private var rig: SnowboarderRig?
    @ObservationIgnored private let camera = Entity()
    @ObservationIgnored private let sun = DirectionalLight()
    @ObservationIgnored private var subscription: EventSubscription?

    // Rider state.
    @ObservationIgnored private var x: Float = 0
    @ObservationIgnored private var z: Float = 5
    @ObservationIgnored private var y: Float = 0
    @ObservationIgnored private var heading: Float = 0
    @ObservationIgnored private var speed: Float = 0
    @ObservationIgnored private var verticalVelocity: Float = 0
    @ObservationIgnored private var isAirborne = false
    @ObservationIgnored private var launchedFromRamp: Int?
    @ObservationIgnored private var airTime: Float = 0
    @ObservationIgnored private var spin: Float = 0
    @ObservationIgnored private var jumpedRamps: Set<Int> = []
    @ObservationIgnored private var previousRamp: Int?

    @ObservationIgnored private var countdownRemaining: Double = 3
    @ObservationIgnored private var rideTime: Double = 0
    @ObservationIgnored private var bannerTime: Float = 0
    @ObservationIgnored private var elapsed: Float = 0
    @ObservationIgnored private var cameraPosition: SIMD3<Float> = .zero
    @ObservationIgnored private var sprayRate: Float = -1
    @ObservationIgnored private var rocketTime: Float = 0
    @ObservationIgnored private var rawRocketCharge: Float = 1

    // MARK: - Setup

    func buildScene(in content: RealityViewCameraContent) async {
        content.add(await SnowboardScene.build(course: course))

        let rig = SnowboarderFactory.build(withSpray: true, withRocket: hasRocket)
        content.add(rig.root)
        self.rig = rig

        camera.components.set(PerspectiveCameraComponent(near: 0.1, far: 3000, fieldOfViewInDegrees: 62))
        content.add(camera)

        sun.light.intensity = 3000
        sun.light.color = UIColor(red: 1, green: 0.97, blue: 0.92, alpha: 1)
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 50, depthBias: 1.5)
        sun.look(at: .zero, from: ProceduralTextures.sunDirection * 100, relativeTo: nil)
        content.add(sun)

        restart()
        subscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.update(dt: Float(event.deltaTime))
        }
    }

    func stop() {
        subscription?.cancel()
        subscription = nil
    }

    func restart() {
        x = 0
        z = 5
        y = SnowboardCourse.snowHeight(x: x, z: z)
        heading = 0
        speed = 0
        verticalVelocity = 0
        isAirborne = false
        launchedFromRamp = nil
        spin = 0
        jumpedRamps = []
        previousRamp = nil
        rampsJumped = 0
        coinsEarned = 0
        speedKmh = 0
        rideTime = 0
        displayTime = 0
        banner = nil
        steering = 0
        rocketCharge = 1
        rawRocketCharge = 1
        rocketTime = 0
        isRocketBurning = false
        countdownRemaining = 3
        phase = .countdown(3)
        cameraPosition = desiredCameraPosition()
        updateVisuals(dt: 0)
    }

    init(hasRocket: Bool = false) {
        self.hasRocket = hasRocket
    }

    /// Lights the rocket backpack: much faster for a moment, and in the air it carries you further.
    func fireRocket() {
        guard hasRocket, phase == .riding, !isRocketBurning, rawRocketCharge >= 1 else { return }
        isRocketBurning = true
        rocketTime = 0
        rawRocketCharge = 0
        rocketCharge = 0
    }

    private func updateRocket(dt: Float) {
        if isRocketBurning {
            rocketTime += dt
            if speed < 32 { speed = min(speed + 10 * dt, 32) }
            if isAirborne { verticalVelocity += 4.5 * dt }
            if rocketTime >= Self.rocketDuration { isRocketBurning = false }
        } else if rawRocketCharge < 1 {
            rawRocketCharge = min(rawRocketCharge + dt / Self.rocketRecharge, 1)
            // Publish in small steps only, so the HUD doesn't redraw every frame.
            if rawRocketCharge >= 1 || rawRocketCharge - rocketCharge >= 0.02 { rocketCharge = rawRocketCharge }
        }
    }

    /// A small hop without a ramp (no coins, just for fun).
    func hop() {
        guard phase == .riding, !isAirborne else { return }
        isAirborne = true
        verticalVelocity = 5
        airTime = 0
        launchedFromRamp = nil
    }

    // MARK: - Frame update

    private func update(dt rawDt: Float) {
        let dt = min(rawDt, 1 / 20)
        elapsed += dt

        switch phase {
        case .loading:
            return
        case .countdown:
            countdownRemaining -= Double(dt)
            if countdownRemaining <= 0 {
                phase = .riding
                speed = 6
            } else {
                let value = Int(countdownRemaining.rounded(.up))
                if phase != .countdown(value) { phase = .countdown(value) }
            }
            updateVisuals(dt: dt)
            return
        case .riding:
            rideTime += Double(dt)
            let rounded = (rideTime * 10).rounded(.down) / 10
            if rounded != displayTime { displayTime = rounded }
        case .finished:
            break
        }

        if let provided = steeringProvider?() {
            steering = provided
        }
        ride(dt: dt)

        if phase == .riding, z > SnowboardCourse.length - 20 {
            phase = .finished
            displayTime = rideTime
        }

        let kmh = Int((speed * 3.6).rounded())
        if kmh != speedKmh { speedKmh = kmh }
        if banner != nil {
            bannerTime -= dt
            if bannerTime <= 0 { banner = nil }
        }
        updateVisuals(dt: dt)
    }

    private func ride(dt: Float) {
        let input = phase == .riding ? steering : 0
        updateRocket(dt: dt)

        // Carving: turning changes the heading; without input the board slowly straightens.
        if !isAirborne {
            heading -= input * 1.6 * dt
            if input == 0 { heading *= exp(-0.8 * dt) }
            heading = min(max(heading, -1.2), 1.2)
        }

        // Gravity pulls downhill; riding across the slope and drag slow down.
        if !isAirborne {
            speed += 9.81 * SnowboardCourse.slope * cos(heading) * dt
            speed -= (0.25 + 0.004 * speed * speed + abs(input) * 0.4) * dt
            if phase == .finished { speed -= 6 * dt }
            speed = max(speed, phase == .riding ? 3 : 0)
        }

        x += speed * sin(heading) * dt
        z += speed * cos(heading) * dt

        // The valley sides push the rider back towards the middle.
        if abs(x) > SnowboardCourse.halfWidth {
            x = SnowboardCourse.halfWidth * (x > 0 ? 1 : -1)
            heading *= 0.5
            speed *= 0.99
        }

        let ground = course.groundHeight(x: x, z: z)
        if isAirborne {
            airTime += dt
            verticalVelocity -= 15 * dt
            y += verticalVelocity * dt
            spin += dt * (airTime > 0.3 ? 6 : 0)
            if y <= ground.height {
                land(on: ground.height)
            }
        } else {
            // Leaving the top of a ramp launches the rider.
            if let ramp = previousRamp, ground.ramp == nil, speed > 5 {
                isAirborne = true
                launchedFromRamp = ramp
                verticalVelocity = speed * 0.42
                airTime = 0
                y = max(y, ground.height)
            } else {
                y = ground.height
            }
        }
        previousRamp = isAirborne ? nil : ground.ramp
    }

    private func land(on height: Float) {
        y = height
        isAirborne = false
        verticalVelocity = 0
        spin = 0
        if let ramp = launchedFromRamp, !jumpedRamps.contains(ramp), phase == .riding {
            jumpedRamps.insert(ramp)
            rampsJumped += 1
            coinsEarned += Self.coinsPerRamp
            onCoins?(Self.coinsPerRamp)
            banner = Banner(text: airTime > 1.1 ? "Mega-Sprung! +\(Self.coinsPerRamp)" : "Super Sprung! +\(Self.coinsPerRamp)")
            bannerTime = 1.4
        }
        launchedFromRamp = nil
    }

    // MARK: - Visuals

    private func updateVisuals(dt: Float) {
        guard let rig else { return }
        let position = SIMD3<Float>(x, y, z)
        rig.root.position = position
        rig.root.orientation = simd_quatf(angle: heading, axis: [0, 1, 0])

        // Follow the slope on the ground, tip the nose with the flight path in the air.
        let slopePitch = atan(SnowboardCourse.slope)
        let pitch = isAirborne ? slopePitch - verticalVelocity * 0.04 : slopePitch
        let lean = (isAirborne ? 0 : steering) * 0.35
        rig.board.orientation = simd_quatf(angle: pitch, axis: [1, 0, 0])
            * simd_quatf(angle: lean, axis: [0, 0, 1])
            * simd_quatf(angle: spin, axis: [0, 1, 0])

        // Crouch on the ground, arms up in the air.
        rig.rider.position = [0, isAirborne ? 0.05 : -0.05 - abs(steering) * 0.08, 0]
        for (index, arm) in rig.arms.enumerated() {
            let side: Float = index == 0 ? -1 : 1
            // Slightly down for balance on the snow, thrown up in the air.
            let raise: Float = isAirborne ? 0.9 : -0.3
            arm.orientation = simd_quatf(angle: side * -raise, axis: [1, 0, 0])
        }

        if let flame = rig.rocketFlame {
            flame.isEnabled = isRocketBurning
            if isRocketBurning { flame.scale = SIMD3(1, 0.8 + 0.4 * abs(sin(elapsed * 30)), 1) }
        }

        if let spray = rig.spray, var emitter = spray.components[ParticleEmitterComponent.self] {
            let rate: Float = isAirborne ? 0 : min(speed * 8 + abs(steering) * 120, 300)
            if abs(rate - sprayRate) > 10 || (rate == 0 && sprayRate != 0) {
                emitter.mainEmitter.birthRate = rate
                spray.components.set(emitter)
                sprayRate = rate
            }
        }

        let desired = desiredCameraPosition()
        if dt > 0 {
            cameraPosition = simd_mix(cameraPosition, desired, SIMD3(repeating: 1 - exp(-8 * dt)))
        } else {
            cameraPosition = desired
        }
        let lookAhead = SIMD3<Float>(x, SnowboardCourse.snowHeight(x: x, z: z + 10) + 1, z + 10)
        camera.look(at: simd_mix(position + [0, 1, 0], lookAhead, SIMD3(repeating: 0.5)), from: cameraPosition, relativeTo: nil)
    }

    private func desiredCameraPosition() -> SIMD3<Float> {
        let behindZ = z - 7
        let ground = SnowboardCourse.snowHeight(x: x, z: behindZ)
        return [x * 0.85, max(ground, y - 2) + 3.6, behindZ]
    }
}

// MARK: - Scene

enum SnowboardScene {
    static func build(course: SnowboardCourse) async -> Entity {
        let root = Entity()
        let snow = await ProceduralTextures.texturedMaterial(ProceduralTextures.groundImage(for: .snow), roughness: 0.6)

        // Snow surface on a grid that follows the slope.
        var terrain = MeshBuilder()
        let halfWidth: Float = 180
        let columns = 60
        let rows = 300
        let startZ: Float = -60
        let endZ = SnowboardCourse.length + 120
        func height(_ x: Float, _ z: Float) -> Float {
            SnowboardCourse.snowHeight(x: x, z: z)
        }
        for row in 0...rows {
            let z = startZ + (endZ - startZ) * Float(row) / Float(rows)
            for column in 0...columns {
                let x = -halfWidth + 2 * halfWidth * Float(column) / Float(columns)
                let dx = height(x + 1, z) - height(x - 1, z)
                let dz = height(x, z + 1) - height(x, z - 1)
                terrain.addVertex([x, height(x, z), z], normal: normalize(SIMD3(-dx, 2, -dz)), uv: SIMD2(x, z) / 8)
            }
        }
        for row in 0..<rows {
            for column in 0..<columns {
                let i0 = UInt32(row * (columns + 1) + column)
                let i1 = i0 + 1
                let i2 = i0 + UInt32(columns + 1)
                let i3 = i2 + 1
                terrain.addTriangle(i0, i1, i3, facing: [0, 1, 0])
                terrain.addTriangle(i0, i3, i2, facing: [0, 1, 0])
            }
        }
        if let entity = terrain.makeEntity(material: snow, name: "slope") {
            root.addChild(entity)
        }

        // Snowy pine trees along both sides of the run.
        var rng = SeededRandom(seed: 808)
        var foliage = MeshBuilder()
        var caps = MeshBuilder()
        var trunks = MeshBuilder()
        for _ in 0..<700 {
            let side: Float = Bool.random(using: &rng) ? 1 : -1
            let x = side * (SnowboardCourse.halfWidth + 3 + rng.float(0...1) * rng.float(0...120))
            let z = rng.float(-40...(SnowboardCourse.length + 100))
            let base = SIMD3<Float>(x, height(x, z) - 0.3, z)
            let size = rng.float(6...12)
            trunks.addCylinder(base: base, radius: size * 0.03, height: size * 0.3, segments: 5)
            for layer: (start: Float, radius: Float, height: Float) in [(0.2, 0.32, 0.5), (0.45, 0.22, 0.45)] {
                let layerBase = base + [0, size * layer.start, 0]
                foliage.addCone(base: layerBase, radius: size * layer.radius, height: size * layer.height, segments: 7)
                caps.addCone(base: layerBase + [0, size * layer.height * 0.45, 0], radius: size * layer.radius * 0.6,
                             height: size * layer.height * 0.57, segments: 7)
            }
        }
        for (builder, color, roughness) in [(foliage, SIMD3<Float>(0.07, 0.2, 0.12), Float(0.95)), (caps, [0.96, 0.97, 1], 0.55), (trunks, [0.3, 0.2, 0.14], 1)] {
            if let entity = builder.makeEntity(material: TrackFactory.colorMaterial(color, roughness: roughness)) {
                root.addChild(entity)
            }
        }

        // Ramps: wooden sides, snowy top, a flag on each side.
        var rampTops = MeshBuilder()
        var rampSides = MeshBuilder()
        var poles = MeshBuilder()
        var flags = MeshBuilder()
        for ramp in course.ramps {
            let l = SnowboardCourse.Ramp.length, w = SnowboardCourse.Ramp.width, h = SnowboardCourse.Ramp.height
            let x0 = ramp.x - w / 2, x1 = ramp.x + w / 2
            let zStart = ramp.z, zEnd = ramp.z + l
            let yStart = height(ramp.x, zStart), yEnd = height(ramp.x, zEnd)
            let a = SIMD3<Float>(x0, yStart + 0.02, zStart), b = SIMD3<Float>(x1, yStart + 0.02, zStart)
            let c = SIMD3<Float>(x1, yEnd + h, zEnd), d = SIMD3<Float>(x0, yEnd + h, zEnd)
            let topNormal = normalize(cross(c - b, a - b))
            rampTops.addQuad(a, b, c, d, normal: topNormal.y < 0 ? -topNormal : topNormal)
            // Back wall and side walls.
            let cLow = SIMD3<Float>(x1, yEnd - 0.5, zEnd), dLow = SIMD3<Float>(x0, yEnd - 0.5, zEnd)
            rampSides.addQuad(dLow, cLow, c, d, normal: [0, 0, 1])
            rampSides.addQuad(a, d, dLow, SIMD3(x0, yStart - 0.3, zStart), normal: [-1, 0, 0])
            rampSides.addQuad(b, SIMD3(x1, yStart - 0.3, zStart), cLow, c, normal: [1, 0, 0])
            for xPole in [x0 - 0.4, x1 + 0.4] {
                let foot = SIMD3<Float>(xPole, height(xPole, zEnd) - 0.2, zEnd)
                poles.addCylinder(base: foot, radius: 0.05, height: 3.2, segments: 5)
                flags.addBox(center: foot + [0, 2.8, -0.35], size: [0.04, 0.6, 0.7])
            }
        }
        if let entity = rampTops.makeEntity(material: TrackFactory.colorMaterial([0.97, 0.98, 1], roughness: 0.4)) { root.addChild(entity) }
        if let entity = rampSides.makeEntity(material: TrackFactory.colorMaterial([0.6, 0.38, 0.18], roughness: 0.8)) { root.addChild(entity) }
        if let entity = poles.makeEntity(material: TrackFactory.colorMaterial([0.2, 0.2, 0.22], roughness: 0.4, metallic: 0.8)) { root.addChild(entity) }
        if let entity = flags.makeEntity(material: RingVisual.glowing(UIColor(red: 1, green: 0.4, blue: 0.0, alpha: 1), intensity: 0.6)) { root.addChild(entity) }

        // Finish arch near the bottom.
        let finishZ = SnowboardCourse.length - 20
        var arch = MeshBuilder()
        for side: Float in [-1, 1] {
            let x = side * (SnowboardCourse.halfWidth - 1)
            arch.addBox(center: [x, height(x, finishZ) + 3, finishZ], size: [0.6, 6, 0.6])
        }
        arch.addBox(center: [0, height(0, finishZ) + 6.2, finishZ], size: [SnowboardCourse.halfWidth * 2, 1.2, 0.4])
        if let entity = arch.makeEntity(material: TrackFactory.colorMaterial([0.85, 0.1, 0.1], roughness: 0.5)) {
            root.addChild(entity)
        }
        return root
    }
}
