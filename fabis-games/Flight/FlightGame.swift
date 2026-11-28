//
//  FlightGame.swift
//  fabis-games
//
//  Runs a stunt flight: flies the plane, helps the player stay on the course,
//  checks the rings and the stunts, and hands out coins.
//

import Observation
import RealityKit
import SwiftUI

/// Steering input, each axis -1 … 1.
struct FlightInput {
    /// Negative = left, positive = right.
    var turn: Float = 0
    /// Positive = nose up.
    var pitch: Float = 0
}

@Observable
final class FlightGame {
    enum Phase: Equatable {
        case loading
        case countdown(Int)
        case flying
        case finished
    }

    /// A short message in the middle of the screen.
    struct Banner: Equatable {
        enum Kind { case good, bad }
        let id = UUID()
        let text: String
        let kind: Kind
    }

    static let coinValue = 5
    static let stuntBonus = 25
    /// Coins lost when flying into an obstacle.
    static let obstaclePenalty = 50
    /// The booster nozzles can be bought once in the menu.
    static let boostItemID = "flight.boost"
    static let boostPrice = 1000
    static let boostDuration: Float = 3
    static let boostRecharge: Float = 5
    static let boostSpeedFactor: Float = 1.7
    /// How close the plane has to get to pick up a coin.
    static let coinPickupRadius: Float = 3.3

    let plane: PlaneSpec
    let course: FlightCourseSpec
    let withObstacles: Bool
    let hasBoosters: Bool

    private(set) var phase: Phase = .loading
    private(set) var coinsCollected = 0
    private(set) var obstaclesHit = 0
    /// 0 … 1, how far the boosters have recharged (1 = ready).
    private(set) var boostCharge: Float = 1
    private(set) var isBoosting = false
    private(set) var stuntsDone = 0
    private(set) var coinsEarned = 0
    private(set) var displayTime: Double = 0
    /// The stunt the player should fly right now.
    private(set) var stuntPrompt: StuntKind?
    private(set) var activeStunt: StuntKind?
    private(set) var banner: Banner?
    private(set) var isTooLow = false

    var coinsTotal: Int { geometry.coins.count }
    var stuntsTotal: Int { geometry.rings.filter { $0.stunt != nil }.count }

    /// Set by the joystick.
    @ObservationIgnored var input = FlightInput()
    /// Polled every frame when steering by tilting.
    @ObservationIgnored var inputProvider: (() -> FlightInput?)?
    /// Called whenever coins are earned.
    @ObservationIgnored var onCoins: ((Int) -> Void)?
    /// Called when coins are lost by hitting an obstacle.
    @ObservationIgnored var onPenalty: ((Int) -> Void)?

    @ObservationIgnored private let geometry: FlightCourseGeometry
    @ObservationIgnored private var rings: [RingVisual] = []
    @ObservationIgnored private var coins: [Entity] = []
    @ObservationIgnored private var obstacles: [ObstacleVisual] = []
    @ObservationIgnored private var shakeTime: Float = 0
    @ObservationIgnored private var boostTime: Float = 0
    @ObservationIgnored private var rawBoostCharge: Float = 1
    @ObservationIgnored private var fieldOfView: Float = 65
    @ObservationIgnored private var rig: PlaneRig?
    @ObservationIgnored private let camera = Entity()
    @ObservationIgnored private let sun = DirectionalLight()
    @ObservationIgnored private var subscription: EventSubscription?

    // Flight state.
    @ObservationIgnored private var position: SIMD3<Float> = .zero
    @ObservationIgnored private var yaw: Float = 0
    @ObservationIgnored private var pitch: Float = 0
    @ObservationIgnored private var bank: Float = 0
    @ObservationIgnored private var rollAngle: Float = 0
    @ObservationIgnored private var stuntTime: Float = 0
    @ObservationIgnored private var stuntStartPitch: Float = 0

    // Course progress.
    @ObservationIgnored private var currentRing = 0
    @ObservationIgnored private var previousSide: Float = -1
    @ObservationIgnored private var stuntWindow: Float = 0
    @ObservationIgnored private var bannerTime: Float = 0
    @ObservationIgnored private var countdownRemaining: Double = 0
    @ObservationIgnored private var flightTime: Double = 0
    @ObservationIgnored private var elapsed: Float = 0

    // Camera.
    @ObservationIgnored private var cameraPosition: SIMD3<Float> = .zero
    @ObservationIgnored private var cameraUp: SIMD3<Float> = [0, 1, 0]

    init(plane: PlaneSpec, course: FlightCourseSpec, withObstacles: Bool = true, hasBoosters: Bool = false) {
        self.plane = plane
        self.course = course
        self.withObstacles = withObstacles
        self.hasBoosters = hasBoosters
        self.geometry = FlightCourseGeometry(spec: course)
    }

    // MARK: - Setup

    func buildScene(in content: RealityViewCameraContent) async {
        let scene = await FlightSceneFactory.build(spec: course, geometry: geometry, withObstacles: withObstacles)
        content.add(scene.root)
        rings = scene.rings
        coins = scene.coins
        obstacles = scene.obstacles

        let rig = PlaneFactory.build(plane, withSmoke: true, withBoosters: hasBoosters)
        content.add(rig.root)
        self.rig = rig

        camera.components.set(PerspectiveCameraComponent(near: 0.3, far: 6000, fieldOfViewInDegrees: 65))
        content.add(camera)

        sun.light.intensity = course.theme.sunIntensity
        sun.light.color = UIColor(red: 1, green: 0.96, blue: 0.88, alpha: 1)
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 80, depthBias: 2)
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
        position = geometry.points[0]
        let tangent = geometry.tangents[0]
        yaw = atan2(tangent.x, tangent.z)
        pitch = 0
        bank = 0
        rollAngle = 0
        activeStunt = nil
        stuntPrompt = nil
        banner = nil
        isTooLow = false
        coinsCollected = 0
        obstaclesHit = 0
        shakeTime = 0
        stuntsDone = 0
        coinsEarned = 0
        displayTime = 0
        flightTime = 0
        currentRing = 0
        previousSide = -1
        countdownRemaining = 3
        phase = .countdown(3)
        input = FlightInput()
        boostTime = 0
        boostCharge = 1
        rawBoostCharge = 1
        isBoosting = false
        for ring in rings { ring.set(.waiting) }
        for coin in coins { coin.isEnabled = true }
        for obstacle in obstacles {
            obstacle.isHit = false
            obstacle.root.isEnabled = true
            obstacle.root.scale = .one
        }
        rings.first?.set(.next)

        let (forward, up) = axes()
        cameraPosition = position - forward * 14 + up * 4
        cameraUp = [0, 1, 0]
        updateVisuals(dt: 0)
    }

    // MARK: - Boost

    /// Fires the booster nozzles when they're bought and charged.
    func boost() {
        guard hasBoosters, phase == .flying, !isBoosting, boostCharge >= 1 else { return }
        isBoosting = true
        boostTime = 0
        boostCharge = 0
        rawBoostCharge = 0
    }

    private func updateBoost(dt: Float) {
        if isBoosting {
            boostTime += dt
            if boostTime >= Self.boostDuration { isBoosting = false }
        } else if rawBoostCharge < 1 {
            rawBoostCharge = min(rawBoostCharge + dt / Self.boostRecharge, 1)
            // Only publish in small steps so the HUD doesn't redraw every frame.
            if rawBoostCharge >= 1 || rawBoostCharge - boostCharge >= 0.02 {
                boostCharge = rawBoostCharge
            }
        }
    }

    // MARK: - Stunts

    /// Starts a looping or a roll (ignored while another stunt is running).
    func perform(_ stunt: StuntKind) {
        guard phase == .flying, activeStunt == nil else { return }
        activeStunt = stunt
        stuntTime = 0
        stuntStartPitch = pitch

        if let stuntPrompt {
            if stuntPrompt == stunt {
                stuntsDone += 1
                earn(Self.stuntBonus)
                show("Super \(stunt.title)! +\(Self.stuntBonus)", .good)
                self.stuntPrompt = nil
            } else {
                show("Gesucht: \(stuntPrompt.title)!", .bad)
            }
        }
    }

    private func updateStunt(dt: Float) {
        guard let activeStunt else { return }
        stuntTime += dt
        switch activeStunt {
        case .loop:
            // A full turn around the wing axis: up, over the top and back down.
            let duration = plane.loopDuration
            let t = min(stuntTime / duration, 1)
            pitch = stuntStartPitch + t * 2 * .pi
            bank += (0 - bank) * min(1, 6 * dt)
            if stuntTime >= duration {
                pitch = stuntStartPitch
                self.activeStunt = nil
            }
        case .roll:
            finishRoll(turns: 1, duration: StuntKind.rollDuration)
        case .corkscrew:
            finishRoll(turns: 2, duration: StuntKind.corkscrewDuration)
        case .inverted:
            // Turn over, stay upside down, turn back.
            let flip = StuntKind.invertedFlip
            let hold = StuntKind.invertedHold
            if stuntTime < flip {
                rollAngle = smooth(stuntTime / flip) * .pi
            } else if stuntTime < flip + hold {
                rollAngle = .pi
            } else {
                rollAngle = .pi + smooth(min((stuntTime - flip - hold) / flip, 1)) * .pi
            }
            if stuntTime >= flip * 2 + hold {
                rollAngle = 0
                self.activeStunt = nil
            }
        }
    }

    /// Rolls around the length axis; the course can still be followed meanwhile.
    private func finishRoll(turns: Float, duration: Float) {
        let t = min(stuntTime / duration, 1)
        rollAngle = smooth(t) * turns * 2 * .pi
        if stuntTime >= duration {
            rollAngle = 0
            activeStunt = nil
        }
    }

    /// Ease in and out so rolls look smooth.
    private func smooth(_ t: Float) -> Float {
        t * t * (3 - 2 * t)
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
                phase = .flying
            } else {
                let value = Int(countdownRemaining.rounded(.up))
                if phase != .countdown(value) { phase = .countdown(value) }
            }
            updateVisuals(dt: dt)
            return
        case .flying:
            flightTime += Double(dt)
            let rounded = (flightTime * 10).rounded(.down) / 10
            if rounded != displayTime { displayTime = rounded }
        case .finished:
            break
        }

        if let provided = inputProvider?() {
            input = provided
        }

        // During a looping the plane follows the loop; rolls keep following the course.
        if activeStunt != .loop {
            steer(dt: dt)
        }
        updateStunt(dt: dt)

        let (forward, _) = axes()
        updateBoost(dt: dt)
        position += forward * plane.speed * (isBoosting ? Self.boostSpeedFactor : 1) * dt

        // Never crash: the plane is lifted when it gets too close to the ground.
        let ground = geometry.terrainHeight(at: SIMD2(position.x, position.z))
        let tooLow = position.y < ground + 8
        if position.y < ground + 5 {
            position.y = ground + 5
            if activeStunt != .loop { pitch = max(pitch, 0.3) }
        }
        if tooLow != isTooLow { isTooLow = tooLow }
        if position.y > 400 { pitch = min(pitch, 0) }

        if phase == .flying {
            collectCoins()
            checkObstacles()
            checkRings()
            if stuntPrompt != nil {
                stuntWindow -= dt
                if stuntWindow <= 0 {
                    show("\(stuntPrompt?.title ?? "Stunt") verpasst", .bad)
                    stuntPrompt = nil
                }
            }
        }

        if banner != nil {
            bannerTime -= dt
            if bannerTime <= 0 { banner = nil }
        }

        updateVisuals(dt: dt)
    }

    /// Mixes the player's input with an autopilot that gently follows the course.
    private func steer(dt: Float) {
        let target = assistTarget()
        let toTarget = target - position
        let desiredYaw = atan2(toTarget.x, toTarget.z)
        let yawError = atan2(sin(desiredYaw - yaw), cos(desiredYaw - yaw))
        let horizontal = SIMD2(toTarget.x, toTarget.z)
        let desiredPitch = atan2(toTarget.y, max(length(horizontal), 1))

        // Right turns lower the yaw angle, so a negative error needs a right turn.
        let assistTurn = min(max(-yawError * 2.2, -1), 1)
        let assistPitch = min(max((desiredPitch - pitch) * 2.5, -1), 1)

        // After the finish the autopilot flies alone.
        let player = phase == .finished ? FlightInput() : input
        let strength: Float = phase == .finished ? 1 : 0.65
        let turn = min(max(player.turn + assistTurn * strength * (1 - 0.5 * abs(player.turn)), -1), 1)
        let pitchInput = min(max(player.pitch + assistPitch * strength * (1 - 0.5 * abs(player.pitch)), -1), 1)

        let targetBank = turn * 1.0
        bank += (targetBank - bank) * min(1, 4 * dt)
        yaw -= sin(bank) * plane.turnRate * 1.3 * dt
        pitch += pitchInput * plane.pitchRate * dt
        pitch = min(max(pitch, -0.9), 0.9)
        // Slowly level out when there's no input.
        pitch *= 1 - 0.3 * dt * (1 - abs(pitchInput))
    }

    /// Aims at the next ring when close, otherwise at a point a little ahead on the course.
    private func assistTarget() -> SIMD3<Float> {
        if phase == .flying, currentRing < geometry.rings.count {
            let ring = geometry.rings[currentRing]
            let side = dot(position - ring.center, ring.normal)
            if side < 0 && side > -90 {
                return ring.center
            }
        }
        let progress = geometry.nearest(to: position).progress
        return geometry.point(atDistance: progress + 55)
    }

    private func checkRings() {
        guard currentRing < geometry.rings.count else { return }
        let ring = geometry.rings[currentRing]
        let offset = position - ring.center
        let side = dot(offset, ring.normal)
        defer { previousSide = side }
        guard previousSide < 0 && side >= 0 else { return }

        // Crossed the ring's plane: inside the ring or next to it? Either way the stunt is asked for.
        let radial = length(offset - ring.normal * side)
        rings[currentRing].set(radial < FlightCourseGeometry.ringRadius + 1.2 ? .passed : .missed)

        if let stunt = ring.stunt {
            stuntPrompt = stunt
            stuntWindow = 6
        }

        currentRing += 1
        previousSide = -1
        if currentRing < rings.count {
            rings[currentRing].set(.next)
        } else {
            stuntPrompt = nil
            displayTime = flightTime
            phase = .finished
        }
    }

    private func checkObstacles() {
        for obstacle in obstacles where !obstacle.isHit {
            let reach = obstacle.kind.radius + 2
            guard distance_squared(obstacle.center, position) < reach * reach else { continue }
            obstacle.isHit = true
            obstaclesHit += 1
            coinsEarned = max(0, coinsEarned - Self.obstaclePenalty)
            onPenalty?(Self.obstaclePenalty)
            show("Autsch! −\(Self.obstaclePenalty)", .bad)
            shakeTime = 0.6
            // The balloon pops, the birds fly off, the cloud blows away.
            obstacle.root.isEnabled = false
        }
    }

    private func collectCoins() {
        let radiusSquared = Self.coinPickupRadius * Self.coinPickupRadius
        for (index, coin) in coins.enumerated() where coin.isEnabled {
            if distance_squared(geometry.coins[index], position) < radiusSquared {
                coin.isEnabled = false
                coinsCollected += 1
                earn(Self.coinValue)
            }
        }
    }

    private func earn(_ coins: Int) {
        coinsEarned += coins
        onCoins?(coins)
    }

    private func show(_ text: String, _ kind: Banner.Kind) {
        banner = Banner(text: text, kind: kind)
        bannerTime = 1.8
    }

    // MARK: - Visuals

    private var orientation: simd_quatf {
        simd_quatf(angle: yaw, axis: [0, 1, 0])
            * simd_quatf(angle: -pitch, axis: [1, 0, 0])
            * simd_quatf(angle: bank + rollAngle, axis: [0, 0, 1])
    }

    private func axes() -> (forward: SIMD3<Float>, up: SIMD3<Float>) {
        let q = orientation
        return (q.act([0, 0, 1]), q.act([0, 1, 0]))
    }

    private func updateVisuals(dt: Float) {
        guard let rig else { return }
        rig.root.position = position
        rig.root.orientation = orientation
        rig.propeller?.orientation = simd_quatf(angle: elapsed * 45, axis: [0, 0, 1])

        if let smoke = rig.smoke, var emitter = smoke.components[ParticleEmitterComponent.self] {
            let rate: Float = activeStunt != nil ? 220 : 45
            if emitter.mainEmitter.birthRate != rate {
                emitter.mainEmitter.birthRate = rate
                smoke.components.set(emitter)
            }
        }

        // Booster flames flicker while boosting; the view widens for a feeling of speed.
        for (index, flame) in rig.boosterFlames.enumerated() {
            flame.isEnabled = isBoosting
            if isBoosting {
                flame.scale = SIMD3(1, 1, 0.85 + 0.3 * abs(sin(elapsed * 30 + Float(index))))
            }
        }
        let targetFOV: Float = isBoosting ? 82 : 65
        fieldOfView += (targetFOV - fieldOfView) * min(1, 3 * dt)
        if var lens = camera.components[PerspectiveCameraComponent.self], abs(lens.fieldOfViewInDegrees - fieldOfView) > 0.05 {
            lens.fieldOfViewInDegrees = fieldOfView
            camera.components.set(lens)
        }

        // Spinning coins.
        let coinSpin = simd_quatf(angle: elapsed * 3, axis: [0, 1, 0])
        for coin in coins where coin.isEnabled {
            coin.orientation = coinSpin
        }

        for obstacle in obstacles {
            obstacle.animate(time: elapsed)
        }

        // Next ring gently pulses.
        for (index, ring) in rings.enumerated() {
            let pulse: Float = index == currentRing && phase == .flying ? 1 + sin(elapsed * 6) * 0.06 : 1
            ring.model.scale = SIMD3(repeating: pulse)
        }

        // Chase camera. During a looping it rolls with the plane so the loop is easy to follow.
        let (forward, up) = axes()
        let desiredUp = activeStunt == .loop ? up : normalize(SIMD3<Float>(0, 1, 0) * 0.85 + up * 0.15)
        let desired = position - forward * 14 + up * 4
        if dt > 0 {
            cameraPosition = simd_mix(cameraPosition, desired, SIMD3(repeating: 1 - exp(-8 * dt)))
            cameraUp = normalize(simd_mix(cameraUp, desiredUp, SIMD3(repeating: 1 - exp(-4 * dt))))
        } else {
            cameraPosition = desired
        }
        // Short shake after hitting an obstacle.
        var shake = SIMD3<Float>.zero
        if shakeTime > 0 {
            shakeTime -= dt
            let strength = max(shakeTime, 0) * 1.2
            shake = SIMD3(sin(elapsed * 61), sin(elapsed * 47), sin(elapsed * 53)) * strength
        }
        camera.look(at: position + forward * 12, from: cameraPosition + shake, upVector: cameraUp, relativeTo: nil)
    }
}
