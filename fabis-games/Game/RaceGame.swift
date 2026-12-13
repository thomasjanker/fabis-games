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
    let withAnimals: Bool

    // State shown by the HUD. Only updated when the displayed value changes.
    private(set) var phase: Phase = .loading
    private(set) var speedKmh = 0
    private(set) var lap = 1
    /// Race time rounded to tenths of a second.
    private(set) var displayTime: Double = 0
    private(set) var lapTimes: [Double] = []
    private(set) var isOffRoad = false
    /// Coins won in the current race (collected minus penalties for hitting animals, never below zero).
    private(set) var coinsCollected = 0
    /// True for a moment after hitting an animal.
    private(set) var showsAnimalHit = false

    /// Coins lost when driving into an animal.
    static let animalPenalty = 50
    /// Value of a single coin on the track.
    static let coinValue = 5
    /// The jump can be bought once in the menu.
    static let jumpItemID = "rally.jump"
    static let jumpPrice = 150
    /// Above this height the car flies over animals.
    static let jumpClearance: Float = 0.6

    /// Set by the on-screen controls.
    @ObservationIgnored var input = DriverInput()
    /// Cruise control slider, 0 (off) … 1 (top speed).
    var cruiseLevel: Float = 0
    /// Called for every coin the car drives through.
    @ObservationIgnored var onCoinCollected: (() -> Void)?
    /// Called when the car hits an animal.
    @ObservationIgnored var onAnimalHit: (() -> Void)?
    /// Polled every frame for continuous steering, e.g. from tilting the device.
    @ObservationIgnored var steeringProvider: (() -> Float?)?

    @ObservationIgnored private let geometry: TrackGeometry
    @ObservationIgnored private var physics: CarPhysics
    @ObservationIgnored private var obstacles: [Obstacle] = []
    @ObservationIgnored private var rig: CarRig?
    @ObservationIgnored private let camera = Entity()
    @ObservationIgnored private let sun = DirectionalLight()
    @ObservationIgnored private var subscription: EventSubscription?
    @ObservationIgnored private var coins: [(entity: Entity, position: SIMD2<Float>)] = []
    @ObservationIgnored private var coinSpin: Float = 0
    @ObservationIgnored private var animals: [Animal] = []
    @ObservationIgnored private var animalRandom = SeededRandom(seed: 99)
    @ObservationIgnored private var hitWarningRemaining: Float = 0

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

    init(car: CarSpec, track: TrackSpec, withAnimals: Bool = true) {
        self.car = car
        self.track = track
        self.withAnimals = withAnimals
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

        let coinRoot = makeCoins()
        content.add(coinRoot)
        content.add(makeAnimals())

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
        cruiseLevel = 0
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
        coinsCollected = 0
        showsAnimalHit = false
        hitWarningRemaining = 0
        respawnCoins()
        respawnAnimals()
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

        if let steeringProvider {
            input.analogSteering = steeringProvider()
        }

        // Only accept input while racing; afterwards the car rolls out.
        var activeInput = phase == .racing ? input : DriverInput()
        if phase == .racing { activeInput.cruise = cruiseLevel }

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

        updateAnimals(dt: dt)
        if phase == .racing {
            collectCoins()
            checkAnimalHits()
            trackLaps()
        }
        if hitWarningRemaining > 0 {
            hitWarningRemaining -= dt
            if hitWarningRemaining <= 0 { showsAnimalHit = false }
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
                respawnCoins()
                respawnAnimals()
            }
        }
        lastProgress = progress
    }

    // MARK: - Coins

    /// Places small groups of coins along the road, alternating between the left, middle and right.
    private func makeCoins() -> Entity {
        let root = Entity()
        root.name = "coins"

        var gold = PhysicallyBasedMaterial()
        gold.baseColor = .init(tint: UIColor(red: 1.0, green: 0.78, blue: 0.18, alpha: 1))
        gold.metallic = .init(floatLiteral: 1)
        gold.roughness = .init(floatLiteral: 0.25)
        gold.emissiveColor = .init(color: UIColor(red: 1.0, green: 0.7, blue: 0.1, alpha: 1))
        gold.emissiveIntensity = 0.35
        let template = ModelEntity(mesh: .generateCylinder(height: 0.14, radius: 0.6), materials: [gold])
        // Stand the disc upright; the parent entity spins it around Y.
        template.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])

        let groupSpacing: Float = 90
        let coinSpacing: Float = 4.5
        let coinsPerGroup = 4
        let lanes: [Float] = [0, 0.55, -0.55, 0.3, -0.3]
        var groupStart: Float = 45
        var group = 0
        while groupStart + Float(coinsPerGroup) * coinSpacing < geometry.length - 20 {
            let lane = lanes[group % lanes.count] * geometry.halfWidth
            for i in 0..<coinsPerGroup {
                let distanceAlong = groupStart + Float(i) * coinSpacing
                let index = geometry.distances.lastIndex(where: { $0 <= distanceAlong }) ?? 0
                let p = geometry.points[index] + geometry.normal(at: index) * lane

                let coin = Entity()
                coin.position = [p.x, 1.2, p.y]
                coin.addChild(template.clone(recursive: true))
                root.addChild(coin)
                coins.append((coin, p))
            }
            groupStart += groupSpacing
            group += 1
        }
        return root
    }

    private func respawnCoins() {
        for coin in coins {
            coin.entity.isEnabled = true
        }
    }

    private func collectCoins() {
        for coin in coins where coin.entity.isEnabled {
            if distance_squared(coin.position, physics.position) < 1.9 * 1.9 {
                coin.entity.isEnabled = false
                coinsCollected += Self.coinValue
                onCoinCollected?()
            }
        }
    }

    // MARK: - Animals

    /// Places animals between the coin groups; they walk back and forth across the road.
    private func makeAnimals() -> Entity {
        let root = Entity()
        root.name = "animals"
        guard withAnimals else { return root }
        let kinds = AnimalKind.kinds(for: track.theme)
        var distanceAlong: Float = 90
        var count = 0
        while distanceAlong < geometry.length - 40 {
            let kind = kinds[count % kinds.count]
            let index = geometry.distances.lastIndex(where: { $0 <= distanceAlong }) ?? 0
            let model = AnimalFactory.build(kind)
            let animal = Animal(kind: kind, root: model.root, legs: model.legs, trackIndex: index)
            root.addChild(model.root)
            animals.append(animal)
            distanceAlong += 180
            count += 1
        }
        return root
    }

    private func respawnAnimals() {
        for animal in animals {
            let edge = geometry.halfWidth + 3
            animal.lateral = animalRandom.float(-edge...edge)
            animal.direction = Bool.random(using: &animalRandom) ? 1 : -1
            animal.state = .walking
            animal.root.isEnabled = true
        }
    }

    private func updateAnimals(dt: Float) {
        let edge = geometry.halfWidth + 3
        for animal in animals where animal.root.isEnabled {
            var moving = true
            switch animal.state {
            case .walking:
                animal.lateral += animal.direction * animal.kind.walkSpeed * dt
                if abs(animal.lateral) > edge {
                    // Reached the roadside: turn around and wait a little.
                    animal.lateral = edge * (animal.lateral > 0 ? 1 : -1)
                    animal.direction = -animal.direction
                    animal.state = .pausing(remaining: animalRandom.float(0.8...3))
                }
                animal.legPhase += dt * animal.kind.walkSpeed * 6
            case .pausing(let remaining):
                moving = false
                animal.state = remaining - dt <= 0 ? .walking : .pausing(remaining: remaining - dt)
            case .fleeing:
                animal.lateral += animal.direction * 7 * dt
                animal.legPhase += dt * 30
                if abs(animal.lateral) > geometry.halfWidth + 25 {
                    animal.root.isEnabled = false
                }
            }

            let normal = geometry.normal(at: animal.trackIndex)
            let p = geometry.points[animal.trackIndex] + normal * animal.lateral
            animal.root.position = [p.x, TrackFactory.roadHeight, p.y]
            let facing = normal * animal.direction
            animal.root.orientation = simd_quatf(angle: atan2(facing.x, facing.y), axis: [0, 1, 0])

            // Diagonal leg pairs swing in opposite directions.
            let swing = moving ? sin(animal.legPhase) * 0.45 : 0
            for (i, leg) in animal.legs.enumerated() {
                let sign: Float = (i == 0 || i == 3) ? 1 : -1
                leg.orientation = simd_quatf(angle: swing * sign, axis: [1, 0, 0])
            }
        }
    }

    /// Makes the car hop (only while racing).
    func jump() {
        guard phase == .racing else { return }
        physics.jump()
    }

    private func checkAnimalHits() {
        guard physics.height < Self.jumpClearance else { return }
        for animal in animals where animal.isActive && animal.root.isEnabled {
            let point = geometry.points[animal.trackIndex]
            let normal = geometry.normal(at: animal.trackIndex)
            let position = point + normal * animal.lateral
            guard physics.collide(with: Obstacle(position: position, radius: animal.kind.radius)) else { continue }

            physics.velocity *= 0.5
            coinsCollected = max(0, coinsCollected - Self.animalPenalty)
            onAnimalHit?()
            showsAnimalHit = true
            hitWarningRemaining = 1.8

            // The animal runs away from the car and leaves the road.
            let carLateral = dot(physics.position - point, normal)
            animal.direction = animal.lateral >= carLateral ? 1 : -1
            animal.state = .fleeing
        }
    }

    // MARK: - Visuals

    private func updateVisuals(dt: Float) {
        guard let rig else { return }
        let position = SIMD3<Float>(physics.position.x, 0, physics.position.y)
        rig.root.position = position + [0, physics.height, 0]
        rig.root.orientation = simd_quatf(angle: physics.heading, axis: [0, 1, 0])

        // Body leans out of corners and dives when braking. A bit of shaking off the road.
        let roll = min(max(physics.lateralAcceleration * 0.01, -0.07), 0.07)
        // In the air the nose tips up and then down for the landing.
        let airPitch = physics.isAirborne ? -physics.verticalVelocity * 0.02 : 0
        let pitch = min(max(-physics.longitudinalAcceleration * 0.005, -0.04), 0.04) + airPitch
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

        // Spinning, gently bobbing coins.
        coinSpin += dt * 3
        let coinRotation = simd_quatf(angle: coinSpin, axis: [0, 1, 0])
        let bob = 1.2 + sin(coinSpin * 0.8) * 0.15
        for coin in coins where coin.entity.isEnabled {
            coin.entity.orientation = coinRotation
            coin.entity.position.y = bob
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
