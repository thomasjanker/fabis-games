//
//  RaceGame.swift
//  fabis-games
//
//  Owns the race: builds the 3D scene, runs the physics every frame,
//  moves the camera and keeps track of laps and time.
//

import Observation
import RealityKit
import SwiftUI

@Observable
final class RaceGame {
    enum Phase: Equatable {
        case loading
        case countdown(Int)
        case racing
        case finished
    }

    let car: CarSpec
    let track: TrackSpec

    // State shown by the HUD. Only updated when the displayed value changes.
    private(set) var phase: Phase = .loading
    private(set) var speedKmh = 0
    private(set) var lap = 1
    /// Race time rounded to tenths of a second.
    private(set) var displayTime: Double = 0
    private(set) var lapTimes: [Double] = []
    private(set) var isOffRoad = false

    /// Set by the on-screen controls.
    @ObservationIgnored var input = DriverInput()

    @ObservationIgnored private let geometry: TrackGeometry
    @ObservationIgnored private var physics: CarPhysics
    @ObservationIgnored private var obstacles: [Obstacle] = []
    @ObservationIgnored private var rig: CarRig?
    @ObservationIgnored private let camera = Entity()
    @ObservationIgnored private let sun = DirectionalLight()
    @ObservationIgnored private var subscription: EventSubscription?

    @ObservationIgnored private var raceTime: Double = 0
    @ObservationIgnored private var lapStartTime: Double = 0
    @ObservationIgnored private var countdownRemaining: Double = 0
    @ObservationIgnored private var passedHalfway = false
    @ObservationIgnored private var lastProgress: Float = 0
    @ObservationIgnored private var cameraPosition: SIMD3<Float> = .zero
    @ObservationIgnored private var cameraHeading: Float = 0
    @ObservationIgnored private var fieldOfView: Float = 60
    @ObservationIgnored private var dustRate: Float = 0
    @ObservationIgnored private var elapsed: Float = 0

    init(car: CarSpec, track: TrackSpec) {
        self.car = car
        self.track = track
        self.geometry = TrackGeometry(spec: track)
        self.physics = CarPhysics(spec: car)
    }

    var totalTime: Double { lapTimes.reduce(0, +) }
    var bestLap: Double? { lapTimes.min() }

    // MARK: - Scene setup

    func buildScene(in content: RealityViewCameraContent) async {
        let scene = await TrackFactory.build(spec: track, geometry: geometry)
        content.add(scene.root)
        obstacles = scene.obstacles

        let rig = CarFactory.build(car, dustColor: dustColor)
        content.add(rig.root)
        self.rig = rig

        camera.components.set(PerspectiveCameraComponent(near: 0.2, far: 4000, fieldOfViewInDegrees: fieldOfView))
        content.add(camera)

        sun.light.intensity = track.theme.sunIntensity
        sun.light.color = UIColor(red: 1, green: 0.96, blue: 0.88, alpha: 1)
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 60, depthBias: 1.5)
        sun.look(at: .zero, from: ProceduralTextures.sunDirection * 100, relativeTo: nil)
        content.add(sun)

        resetRace()
        subscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.update(dt: Float(event.deltaTime))
        }
    }

    func stop() {
        subscription?.cancel()
        subscription = nil
    }

    func resetRace() {
        physics = CarPhysics(spec: car)
        let tangent = geometry.tangents[0]
        physics.position = geometry.points[0] - tangent * 10
        physics.heading = atan2(tangent.x, tangent.y)

        input = DriverInput()
        raceTime = 0
        lapStartTime = 0
        countdownRemaining = 3
        passedHalfway = false
        lastProgress = geometry.nearest(to: physics.position).progress
        lap = 1
        lapTimes = []
        displayTime = 0
        speedKmh = 0
        isOffRoad = false
        phase = .countdown(3)

        // Put the camera straight behind the car.
        cameraHeading = physics.heading
        cameraPosition = desiredCameraPosition()
        updateVisuals(dt: 0)
    }

    private var dustColor: UIColor {
        switch track.theme {
        case .forest: UIColor(red: 0.55, green: 0.48, blue: 0.38, alpha: 1)
        case .desert: UIColor(red: 0.86, green: 0.70, blue: 0.50, alpha: 1)
        case .snow: UIColor(red: 0.97, green: 0.98, blue: 1.0, alpha: 1)
        }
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
                phase = .racing
            } else {
                let value = Int(countdownRemaining.rounded(.up))
                if phase != .countdown(value) { phase = .countdown(value) }
            }
        case .racing:
            raceTime += Double(dt)
            let rounded = (raceTime * 10).rounded(.down) / 10
            if rounded != displayTime { displayTime = rounded }
        case .finished:
            break
        }

        // Only accept input while racing; afterwards the car rolls out.
        let activeInput = phase == .racing ? input : DriverInput()

        let nearest = geometry.nearest(to: physics.position)
        let onRoad = nearest.distance <= geometry.halfWidth + 0.4
        let surface = onRoad
            ? Surface(grip: track.roadGrip, drag: 0, speedFactor: 1)
            : Surface(grip: track.roadGrip * 0.85, drag: 0.2 + (1 - car.offroad) * 0.5, speedFactor: 0.4 + 0.45 * car.offroad)
        physics.update(dt: dt, input: activeInput, surface: surface)
        if phase == .finished {
            physics.velocity *= max(0, 1 - 0.8 * dt)
        }

        keepCarInsideWorld()
        for obstacle in obstacles where distance_squared(obstacle.position, physics.position) < 16 {
            _ = physics.collide(with: obstacle)
        }

        if phase == .racing {
            trackLaps()
        }

        let speed = Int((physics.speed * 3.6).rounded())
        if speed != speedKmh { speedKmh = speed }
        if onRoad == isOffRoad { isOffRoad = !onRoad }

        updateVisuals(dt: dt)
    }

    /// Stops the car from driving away into the hills.
    private func keepCarInsideWorld() {
        let limit = geometry.halfWidth + 30
        let nearest = geometry.nearest(to: physics.position)
        guard nearest.distance > limit else { return }
        let anchor = geometry.points[nearest.index]
        let outward = normalize(physics.position - anchor)
        physics.position = anchor + outward * limit
        let into = dot(physics.velocity, outward)
        if into > 0 { physics.velocity -= outward * into }
        physics.velocity *= 0.9
    }

    private func trackLaps() {
        let progress = geometry.nearest(to: physics.position).progress
        let length = geometry.length
        if progress > length * 0.4 && progress < length * 0.6 {
            passedHalfway = true
        }
        // Crossing the start/finish line in driving direction.
        if lastProgress > length * 0.8 && progress < length * 0.2 && passedHalfway {
            lapTimes.append(raceTime - lapStartTime)
            lapStartTime = raceTime
            passedHalfway = false
            if lapTimes.count >= track.laps {
                displayTime = raceTime
                phase = .finished
            } else {
                lap += 1
            }
        }
        lastProgress = progress
    }

    // MARK: - Visuals

    private func updateVisuals(dt: Float) {
        guard let rig else { return }
        let position = SIMD3<Float>(physics.position.x, 0, physics.position.y)
        rig.root.position = position
        rig.root.orientation = simd_quatf(angle: physics.heading, axis: [0, 1, 0])

        // Body leans out of corners and dives when braking. A bit of shaking off the road.
        let roll = min(max(physics.lateralAcceleration * 0.01, -0.07), 0.07)
        let pitch = min(max(-physics.longitudinalAcceleration * 0.005, -0.04), 0.04)
        rig.body.orientation = simd_quatf(angle: pitch, axis: [1, 0, 0]) * simd_quatf(angle: roll, axis: [0, 0, 1])
        let shake = isOffRoad ? sin(elapsed * 45) * min(physics.speed / 20, 1) * 0.02 : 0
        rig.body.position = [0, shake, 0]

        for pivot in rig.steeringPivots {
            pivot.orientation = simd_quatf(angle: -physics.steerAngle, axis: [0, 1, 0])
        }
        let spin = simd_quatf(angle: physics.wheelRotation / rig.wheelRadius, axis: [1, 0, 0])
        for spinner in rig.wheelSpinners {
            spinner.orientation = spin
        }

        // More dust when driving fast or sliding.
        if let dust = rig.dust {
            let rate = min(physics.speed * 4 + physics.slip * 25, 260) * (isOffRoad ? 1.5 : 1)
            if abs(rate - dustRate) > 4 || (rate == 0 && dustRate != 0),
               var emitter = dust.components[ParticleEmitterComponent.self] {
                emitter.mainEmitter.birthRate = rate
                dust.components.set(emitter)
                dustRate = rate
            }
        }

        // Chase camera that follows smoothly behind the car.
        let headingDelta = atan2(sin(physics.heading - cameraHeading), cos(physics.heading - cameraHeading))
        cameraHeading += headingDelta * (dt > 0 ? 1 - exp(-4 * dt) : 1)
        let desired = desiredCameraPosition()
        cameraPosition = dt > 0 ? simd_mix(cameraPosition, desired, SIMD3(repeating: 1 - exp(-7 * dt))) : desired
        let cameraForward = SIMD3<Float>(sin(cameraHeading), 0, cos(cameraHeading))
        camera.look(at: position + cameraForward * 3 + [0, 1.0, 0], from: cameraPosition, relativeTo: nil)

        let targetFOV = 60 + min(physics.speed * 3.6, 200) * 0.06
        fieldOfView += (targetFOV - fieldOfView) * min(1, 2 * dt)
        if var lens = camera.components[PerspectiveCameraComponent.self] {
            lens.fieldOfViewInDegrees = fieldOfView
            camera.components.set(lens)
        }
    }

    private func desiredCameraPosition() -> SIMD3<Float> {
        let position = SIMD3<Float>(physics.position.x, 0, physics.position.y)
        let backward = -SIMD3<Float>(sin(cameraHeading), 0, cos(cameraHeading))
        return position + backward * 7.2 + [0, 2.6, 0]
    }

    // MARK: - Formatting

    static func format(_ time: Double) -> String {
        let minutes = Int(time) / 60
        let seconds = time - Double(minutes * 60)
        return String(format: "%d:%04.1f", minutes, seconds)
    }
}
