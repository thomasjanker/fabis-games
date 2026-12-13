//
//  OffroadGame.swift
//  fabis-games
//
//  Free driving with an off-road vehicle. Reach the five goals and collect coins
//  on the way. Stone can be driven on, but cliffs are walls from below and drops
//  from above – fall too far and the car explodes. On the beach the sea waits.
//

import Observation
import RealityKit
import SwiftUI

/// An animal wandering around freely in the off-road landscape.
private final class Roamer {
    enum State {
        case walking
        case pausing
        case fleeing
    }

    let kind: AnimalKind
    let root: Entity
    let legs: [Entity]
    var position: SIMD2<Float>
    var heading: Float
    var state: State = .walking
    var timer: Float = 0
    var legPhase: Float = 0

    init(kind: AnimalKind, model: (root: Entity, legs: [Entity]), position: SIMD2<Float>, heading: Float) {
        self.kind = kind
        self.root = model.root
        self.legs = model.legs
        self.position = position
        self.heading = heading
    }
}

@Observable
final class OffroadGame: DriverInputReceiver {
    enum Phase: Equatable {
        case loading
        case driving
        case crashed
        case finished
    }

    struct Banner: Equatable {
        let id = UUID()
        let text: String
        let isGood: Bool
    }

    static let coinValue = 5
    static let goalBonus = 25
    /// Falling speed under the open parachute (m/s).
    static let parachuteSinkRate: Float = 3.5

    let car: CarSpec
    let land: OffroadLand
    let hasParachute: Bool
    let hasJet: Bool
    /// 0 … 1, how much jet fuel is left (refills when the jet is off).
    private(set) var jetFuel: Float = 1
    private(set) var isJetBurning = false
    /// Set by the DÜSE button while it is held.
    @ObservationIgnored var jetHeld = false
    /// True while falling high enough that the parachute can be opened.
    private(set) var canOpenParachute = false
    private(set) var isParachuteOpen = false

    // HUD state, only updated when the shown value changes.
    private(set) var phase: Phase = .loading
    private(set) var speedKmh = 0
    private(set) var altitude = 0
    private(set) var coinsEarned = 0
    private(set) var goalsReached: Set<Int> = []
    private(set) var displayTime: Double = 0
    private(set) var banner: Banner?
    /// True while driving towards a drop.
    private(set) var isNearEdge = false
    /// Direction to the nearest goal not yet reached, relative to the camera (radians, 0 = straight ahead).
    private(set) var targetAngle: Double = 0
    private(set) var targetName = ""
    private(set) var targetDistance = 0
    private(set) var crashes = 0

    var goalsTotal: Int { terrain.goals.count }

    @ObservationIgnored var input = DriverInput()
    /// Cruise control slider, 0 (off) … 1 (top speed).
    var cruiseLevel: Float = 0
    var topSpeedKmh: Float { car.topSpeedKmh }
    @ObservationIgnored var steeringProvider: (() -> Float?)?
    @ObservationIgnored var onCoins: ((Int) -> Void)?

    @ObservationIgnored private let terrain: OffroadTerrain
    @ObservationIgnored private var physics: CarPhysics
    @ObservationIgnored private var rig: CarRig?
    @ObservationIgnored private var obstacles: [Obstacle] = []
    @ObservationIgnored private var flags: [ModelEntity] = []
    @ObservationIgnored private var coins: [(entity: Entity, position: SIMD3<Float>)] = []
    @ObservationIgnored private var animals: [Roamer] = []
    @ObservationIgnored private var random = SeededRandom(seed: 77)
    @ObservationIgnored private var sceneRoot: Entity?
    @ObservationIgnored private let camera = Entity()
    @ObservationIgnored private let sun = DirectionalLight()
    @ObservationIgnored private var subscription: EventSubscription?

    // Vertical motion and tilt.
    @ObservationIgnored private var y: Float = 0
    @ObservationIgnored private var verticalVelocity: Float = 0
    @ObservationIgnored private var isAirborne = false
    @ObservationIgnored private var tilt = simd_quatf(angle: 0, axis: [0, 1, 0])

    /// Recent places where the car stood safely; after a crash it starts again there.
    @ObservationIgnored private var safeSpots: [(time: Double, position: SIMD2<Float>, heading: Float)] = []
    @ObservationIgnored private var crashTime: Float = 0
    @ObservationIgnored private var sinking = false
    @ObservationIgnored private var effect: Entity?
    @ObservationIgnored private var debris: [(entity: Entity, velocity: SIMD3<Float>, spin: SIMD3<Float>)] = []

    @ObservationIgnored private var driveTime: Double = 0
    @ObservationIgnored private var elapsed: Float = 0
    @ObservationIgnored private var bannerTime: Float = 0
    @ObservationIgnored private var coinSpin: Float = 0
    @ObservationIgnored private var wheelSpin: Float = 0
    @ObservationIgnored private var cameraPosition: SIMD3<Float> = .zero
    @ObservationIgnored private var cameraHeading: Float = 0
    @ObservationIgnored private var dustRate: Float = 0
    @ObservationIgnored private var shake: Float = 0
    @ObservationIgnored private var parachute: Entity?
    /// 0 … 1 while unfolding, then 1; counts down to 0 while vanishing after the landing.
    @ObservationIgnored private var parachuteScale: Float = 0
    @ObservationIgnored private var parachuteVanishing = false
    @ObservationIgnored private var parachutePuff: Entity?
    @ObservationIgnored private var jetFlames: Entity?
    @ObservationIgnored private var rawJetFuel: Float = 1

    init(car: CarSpec, land: OffroadLand, hasParachute: Bool = false, hasJet: Bool = false) {
        self.car = car
        self.land = land
        self.hasParachute = hasParachute
        self.hasJet = hasJet
        terrain = OffroadTerrain(land: land)
        physics = CarPhysics(spec: car)
    }

    // MARK: - Setup

    func buildScene(in content: RealityViewCameraContent) async {
        let scene = await OffroadSceneFactory.build(terrain: terrain)
        content.add(scene.root)
        sceneRoot = scene.root
        obstacles = scene.obstacles
        flags = scene.flags
        content.add(makeCoins())
        content.add(makeAnimals())

        let dust: UIColor = switch land {
        case .mountains: UIColor(red: 0.5, green: 0.42, blue: 0.3, alpha: 1)
        case .beach: UIColor(red: 0.9, green: 0.82, blue: 0.62, alpha: 1)
        case .canyon: UIColor(red: 0.85, green: 0.55, blue: 0.35, alpha: 1)
        }
        let rig = CarFactory.build(car, dustColor: dust)
        content.add(rig.root)
        self.rig = rig
        if hasJet {
            let flames = Self.makeJet(for: car.bodyStyle)
            rig.root.addChild(flames.nozzles)
            flames.flames.isEnabled = false
            rig.root.addChild(flames.flames)
            jetFlames = flames.flames
        }
        if hasParachute {
            let parachute = OffroadSceneFactory.makeParachute(roofHeight: car.bodyStyle == .monster ? 3.3 : 2.1)
            parachute.isEnabled = false
            rig.root.addChild(parachute)
            self.parachute = parachute
        }

        camera.components.set(PerspectiveCameraComponent(near: 0.2, far: 3000, fieldOfViewInDegrees: 62))
        content.add(camera)

        sun.light.intensity = land == .canyon ? 4000 : 3600
        sun.light.color = UIColor(red: 1, green: 0.96, blue: 0.88, alpha: 1)
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 60, depthBias: 1.5)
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
        goalsReached = []
        coinsEarned = 0
        driveTime = 0
        displayTime = 0
        crashes = 0
        banner = nil
        for coin in coins { coin.entity.isEnabled = true }
        for flag in flags { flag.model?.materials = [RingVisual.glowing(OffroadSceneFactory.flagColor, intensity: 0.8)] }
        safeSpots = []
        respawn(at: terrain.start, heading: terrain.startHeading)
        phase = .driving
    }

    private func respawn(at position: SIMD2<Float>, heading: Float) {
        clearEffects()
        physics = CarPhysics(spec: car)
        physics.position = position
        physics.heading = heading
        input = DriverInput()
        cruiseLevel = 0
        y = terrain.height(at: position)
        verticalVelocity = 0
        isAirborne = false
        sinking = false
        isNearEdge = false
        closeParachute(animated: false)
        rig?.root.isEnabled = true
        tilt = groundTilt()
        cameraHeading = heading
        cameraPosition = desiredCameraPosition()
        updateVisuals(dt: 0)
    }

    // MARK: - Frame update

    private func update(dt rawDt: Float) {
        let dt = min(rawDt, 1 / 20)
        elapsed += dt

        switch phase {
        case .loading:
            return
        case .driving:
            driveTime += Double(dt)
            let rounded = (driveTime * 10).rounded(.down) / 10
            if rounded != displayTime { displayTime = rounded }
            if let steeringProvider { input.analogSteering = steeringProvider() }
            input.cruise = cruiseLevel
            drive(dt: dt, input: input)
            if phase == .driving {
                collectCoins()
                checkGoals()
            }
        case .finished:
            drive(dt: dt, input: DriverInput())
            physics.velocity *= max(0, 1 - 1.5 * dt)
        case .crashed:
            updateCrash(dt: dt)
        }

        updateAnimals(dt: dt)
        if banner != nil {
            bannerTime -= dt
            if bannerTime <= 0 { banner = nil }
        }
        let kmh = phase == .crashed ? 0 : Int((physics.speed * 3.6).rounded())
        if kmh != speedKmh { speedKmh = kmh }
        let meters = Int((y - (terrain.waterLevel ?? 0)).rounded())
        if meters != altitude { altitude = meters }
        updateTarget()
        updateVisuals(dt: dt)
    }

    private func drive(dt: Float, input: DriverInput) {
        let previous = physics.position
        let gradient = terrain.gradient(at: previous)
        let steepness = length(gradient)

        var active = input
        var surface = Surface(grip: 1, drag: 0.05, speedFactor: 1)
        if isAirborne {
            // No traction in the air.
            active = DriverInput()
            surface = Surface(grip: 0, drag: 0, speedFactor: 1)
        } else {
            // Gravity pulls downhill; climbing steep stone is slow.
            physics.velocity += -gradient / (1 + steepness * steepness) * 9.81 * dt
            if dot(physics.velocity, gradient) > 0 {
                surface.speedFactor = max(0.35, 1 - 0.45 * steepness)
            }
            if terrain.isUnderwater(previous, depth: 0.2) {
                // Wading through shallow water.
                surface.speedFactor = 0.45
                surface.drag = 0.8
            }
        }
        physics.update(dt: dt, input: active, surface: surface)
        updateJet(dt: dt)

        keepInside()
        for obstacle in obstacles where distance_squared(obstacle.position, physics.position) < 16 {
            _ = physics.collide(with: obstacle)
        }
        hitAnimals()

        // Cliffs: from below they're a wall, from above the car drives over the edge and falls.
        let moved = max(distance(previous, physics.position), 0.001)
        let rise = (terrain.height(at: physics.position) - (isAirborne ? y : terrain.height(at: previous))) / moved
        if rise > OffroadTerrain.cliffLimit, (!isAirborne || terrain.height(at: physics.position) > y + 1) {
            let wallGradient = terrain.gradient(at: physics.position)
            physics.position = previous
            let wall = length(wallGradient) > 0.01 ? normalize(wallGradient) : physics.forward
            let into = dot(physics.velocity, wall)
            if into > 0 { physics.velocity -= wall * into * 1.5 }
            physics.velocity *= 0.6
            if into > 6 { shake = 0.2 }
        } else if !isAirborne, rise < -OffroadTerrain.cliffLimit {
            isAirborne = true
            verticalVelocity = min(verticalVelocity, 0)
        }

        // Follow the ground, or fly over crests and fall back down.
        let ground = terrain.height(at: physics.position)
        if isAirborne {
            if isParachuteOpen {
                // The canopy brakes the fall; the car glides forward and can be steered a little.
                verticalVelocity += (-Self.parachuteSinkRate - verticalVelocity) * min(1, 3 * dt)
                physics.heading -= input.steering * 0.9 * dt
                physics.velocity += (physics.forward * 6 - physics.velocity) * min(1, 1.5 * dt)
            } else {
                verticalVelocity -= 20 * dt
            }
            y += verticalVelocity * dt
            if y <= ground {
                if isParachuteOpen { closeParachute(animated: true) }
                if verticalVelocity < -car.crashSpeed, phase == .driving {
                    y = ground
                    crash(splash: false, message: "BUMM! Abgestürzt!")
                    return
                }
                y = ground
                isAirborne = false
                shake = min(-verticalVelocity * 0.02, 0.3)
            }
        } else {
            let groundRate = (ground - y) / dt
            if groundRate < verticalVelocity - 20 * dt - 1.5, physics.speed > 8 {
                isAirborne = true
                verticalVelocity -= 20 * dt
                y += verticalVelocity * dt
            } else {
                verticalVelocity = groundRate
                y = ground
            }
        }

        let canOpen = hasParachute && isAirborne && !isParachuteOpen && verticalVelocity < -1 && y - ground > 3
        if canOpen != canOpenParachute { canOpenParachute = canOpen }

        guard phase == .driving else { return }
        // Too deep in the sea: the car sinks.
        if isParachuteOpen, let water = terrain.waterLevel, y < water + 0.3 {
            closeParachute(animated: true)
        }
        if let water = terrain.waterLevel, y < water - 1.1 {
            crash(splash: true, message: "PLATSCH! Ins Meer gefahren!")
            return
        }

        // Warn when the ground ahead drops away.
        let ahead = physics.position + physics.forward * 7
        let nearEdge = !isAirborne && physics.forwardSpeed > 2 && ground - terrain.height(at: ahead) > 6
        if nearEdge != isNearEdge { isNearEdge = nearEdge }

        // Remember safe places to start again after a crash.
        if !isAirborne, steepness < 0.4, !nearEdge, !terrain.isUnderwater(physics.position, depth: -0.3),
           safeSpots.last.map({ driveTime - $0.time > 1 }) ?? true {
            safeSpots.append((driveTime, physics.position, physics.heading))
            if safeSpots.count > 20 { safeSpots.removeFirst() }
        }
    }

    private func keepInside() {
        let limit = OffroadTerrain.limit
        for axis in 0..<2 where abs(physics.position[axis]) > limit {
            physics.position[axis] = limit * (physics.position[axis] > 0 ? 1 : -1)
            physics.velocity[axis] = 0
        }
    }

    // MARK: - Coins and goals

    private func makeCoins() -> Entity {
        let root = Entity()
        var gold = PhysicallyBasedMaterial()
        gold.baseColor = .init(tint: UIColor(red: 1.0, green: 0.78, blue: 0.18, alpha: 1))
        gold.metallic = .init(floatLiteral: 1)
        gold.roughness = .init(floatLiteral: 0.25)
        gold.emissiveColor = .init(color: UIColor(red: 1.0, green: 0.7, blue: 0.1, alpha: 1))
        gold.emissiveIntensity = 0.35
        let template = ModelEntity(mesh: .generateCylinder(height: 0.14, radius: 0.6), materials: [gold])
        template.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        for position in terrain.coinPositions() {
            let coin = Entity()
            coin.position = position
            coin.addChild(template.clone(recursive: true))
            root.addChild(coin)
            coins.append((coin, position))
        }
        return root
    }

    private func collectCoins() {
        let car = SIMD3<Float>(physics.position.x, y + 1, physics.position.y)
        for coin in coins where coin.entity.isEnabled && distance_squared(coin.position, car) < 2.4 * 2.4 {
            coin.entity.isEnabled = false
            coinsEarned += Self.coinValue
            onCoins?(Self.coinValue)
        }
    }

    private func checkGoals() {
        for (index, goal) in terrain.goals.enumerated() where !goalsReached.contains(index) {
            guard distance(goal.position, physics.position) < 9, abs(y - terrain.height(at: goal.position)) < 4 else { continue }
            goalsReached.insert(index)
            coinsEarned += Self.goalBonus
            onCoins?(Self.goalBonus)
            flags[index].model?.materials = [RingVisual.glowing(OffroadSceneFactory.reachedColor, intensity: 0.8)]
            if goalsReached.count == goalsTotal {
                phase = .finished
                displayTime = driveTime
            } else {
                show(Banner(text: "\(goal.name)! +\(Self.goalBonus)", isGood: true), for: 2.2)
            }
        }
    }

    private func updateTarget() {
        let open = terrain.goals.enumerated().filter { !goalsReached.contains($0.offset) }
        guard let nearest = open.min(by: { distance($0.element.position, physics.position) < distance($1.element.position, physics.position) }) else {
            if !targetName.isEmpty { targetName = "" }
            return
        }
        let offset = nearest.element.position - physics.position
        // Heading 0 drives towards +Z; positive angles are to the left.
        var angle = atan2(offset.x, offset.y) - cameraHeading
        angle = atan2(sin(angle), cos(angle))
        let rounded = Double((-angle * 20).rounded() / 20)
        if rounded != targetAngle { targetAngle = rounded }
        if nearest.element.name != targetName { targetName = nearest.element.name }
        let meters = Int((length(offset) / 10).rounded()) * 10
        if meters != targetDistance { targetDistance = meters }
    }

    private func show(_ banner: Banner, for duration: Float) {
        self.banner = banner
        bannerTime = duration
    }

    // MARK: - Animals

    private var animalKinds: [AnimalKind] {
        switch land {
        case .mountains: [.cow, .cow, .goat, .deer]
        case .beach: [.crab]
        case .canyon: [.camel, .goat]
        }
    }

    private func makeAnimals() -> Entity {
        let root = Entity()
        let kinds = animalKinds
        var attempts = 0
        while animals.count < 22, attempts < 2000 {
            attempts += 1
            // Crabs stay near the water, the others anywhere on gentle ground.
            let p = SIMD2<Float>(random.float(-320...320), random.float(-320...320))
            guard isGoodGround(p), distance(p, terrain.start) > 30 else { continue }
            let kind = kinds[animals.count % kinds.count]
            if kind == .crab, terrain.height(at: p) > 4 { continue }
            let animal = Roamer(kind: kind, model: AnimalFactory.build(kind), position: p, heading: random.float(0...(2 * .pi)))
            animal.timer = random.float(1...5)
            root.addChild(animal.root)
            animals.append(animal)
        }
        return root
    }

    private func isGoodGround(_ p: SIMD2<Float>) -> Bool {
        abs(p.x) < 330 && abs(p.y) < 330 && length(terrain.gradient(at: p)) < 0.55 && !terrain.isUnderwater(p, depth: -0.2)
    }

    private func updateAnimals(dt: Float) {
        for animal in animals {
            animal.timer -= dt
            var speed: Float = 0
            switch animal.state {
            case .walking:
                speed = animal.kind.walkSpeed
                if animal.timer <= 0 {
                    animal.state = .pausing
                    animal.timer = random.float(1...4)
                }
            case .pausing:
                if animal.timer <= 0 {
                    animal.state = .walking
                    animal.timer = random.float(3...8)
                    animal.heading += random.float(-1.5...1.5)
                }
            case .fleeing:
                speed = animal.kind.walkSpeed * 4
                if animal.timer <= 0 {
                    animal.state = .walking
                    animal.timer = random.float(2...5)
                }
            }
            if speed > 0 {
                let direction = SIMD2<Float>(sin(animal.heading), cos(animal.heading))
                let next = animal.position + direction * speed * dt
                // Turn around before cliffs, water or the edge of the world.
                if isGoodGround(next + direction * 2), animal.kind != .crab || terrain.height(at: next) < 5 {
                    animal.position = next
                } else {
                    animal.heading += .pi * random.float(0.6...1.4)
                }
                animal.legPhase += dt * speed * 6
            }

            let ground = terrain.height(at: animal.position)
            animal.root.position = [animal.position.x, ground, animal.position.y]
            // Crabs scuttle sideways.
            let facing = animal.heading + (animal.kind == .crab ? .pi / 2 : 0)
            animal.root.orientation = simd_quatf(angle: facing, axis: [0, 1, 0])
            let swing = speed > 0 ? sin(animal.legPhase) * 0.45 : 0
            for (i, leg) in animal.legs.enumerated() {
                let sign: Float = (i == 0 || i == 3) ? 1 : -1
                leg.orientation = simd_quatf(angle: swing * sign, axis: [1, 0, 0])
            }
        }
    }

    /// The car bumps into animals; they jump aside and run away.
    private func hitAnimals() {
        guard !isAirborne || y - terrain.height(at: physics.position) < 1 else { return }
        for animal in animals where distance_squared(animal.position, physics.position) < 9 {
            guard physics.collide(with: Obstacle(position: animal.position, radius: animal.kind.radius)) else { continue }
            let away = animal.position - physics.position
            animal.heading = atan2(away.x, away.y)
            animal.state = .fleeing
            animal.timer = 3
        }
    }

    // MARK: - Jet

    private static let jetThrust: Float = 15
    private static let jetDuration: Float = 4
    private static let jetRecharge: Float = 6

    private func updateJet(dt: Float) {
        guard hasJet else { return }
        let burning = jetHeld && rawJetFuel > 0 && phase == .driving
        if burning {
            physics.velocity += physics.forward * Self.jetThrust * dt
            // In the air the jet carries the car further.
            if isAirborne { verticalVelocity += 9 * dt }
            rawJetFuel = max(0, rawJetFuel - dt / Self.jetDuration)
        } else if rawJetFuel < 1 {
            rawJetFuel = min(1, rawJetFuel + dt / Self.jetRecharge)
        }
        // Publish in small steps only, so the HUD doesn't redraw every frame.
        if abs(rawJetFuel - jetFuel) >= 0.02 || (rawJetFuel >= 1 && jetFuel < 1) || (rawJetFuel <= 0 && jetFuel > 0) {
            jetFuel = rawJetFuel
        }
        if burning != isJetBurning { isJetBurning = burning }
    }

    /// Two nozzles at the back of the car and the flames that shoot out of them.
    private static func makeJet(for style: CarBodyStyle) -> (nozzles: Entity, flames: Entity) {
        let (rearZ, height): (Float, Float) = switch style {
        case .buggy: (-1.75, 0.95)
        case .monster: (-2.45, 1.75)
        default: (-2.55, 1.15)
        }
        let nozzles = Entity()
        let flames = Entity()
        let metal = TrackFactory.colorMaterial([0.3, 0.3, 0.32], roughness: 0.3, metallic: 1)
        let outer = RingVisual.glowing(UIColor(red: 1, green: 0.45, blue: 0.05, alpha: 1), intensity: 2)
        let inner = RingVisual.glowing(UIColor(red: 1, green: 0.9, blue: 0.4, alpha: 1), intensity: 3)
        // Rotates the Y axis of the generated shapes so it points backwards (-Z).
        let backwards = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        for x: Float in [-0.45, 0.45] {
            let nozzle = ModelEntity(mesh: .generateCylinder(height: 0.6, radius: 0.2), materials: [metal])
            nozzle.position = [x, height, rearZ + 0.1]
            nozzle.orientation = backwards
            nozzles.addChild(nozzle)
            for (radius, length, material) in [(Float(0.2), Float(1.8), outer), (0.11, 1.2, inner)] {
                let flame = ModelEntity(mesh: .generateCone(height: length, radius: radius), materials: [material])
                // The cone's tip points away from the car.
                flame.position = [x, height, rearZ - 0.2 - length / 2]
                flame.orientation = backwards
                flames.addChild(flame)
            }
        }
        return (nozzles, flames)
    }

    // MARK: - Parachute

    /// Opens the parachute while falling.
    func openParachute() {
        guard canOpenParachute, phase == .driving, let parachute else { return }
        isParachuteOpen = true
        canOpenParachute = false
        parachuteVanishing = false
        parachuteScale = 0.05
        parachute.isEnabled = true
    }

    /// Back on the ground the parachute vanishes in a puff of smoke.
    private func closeParachute(animated: Bool) {
        if isParachuteOpen { isParachuteOpen = false }
        guard let parachute else { return }
        if animated, parachute.isEnabled {
            parachuteVanishing = true
            // Only one puff at a time; the previous one has long faded.
            parachutePuff?.removeFromParent()
            let puff = Self.emitter(.puff)
            puff.position = parachute.position(relativeTo: nil) + [0, 4.5, 0]
            sceneRoot?.addChild(puff)
            parachutePuff = puff
        } else {
            parachuteVanishing = false
            parachuteScale = 0
            parachute.isEnabled = false
        }
    }

    private func updateParachute(dt: Float) {
        guard let parachute, parachute.isEnabled else { return }
        if parachuteVanishing {
            parachuteScale -= dt * 2.5
            if parachuteScale <= 0 {
                parachuteScale = 0
                parachuteVanishing = false
                parachute.isEnabled = false
                return
            }
        } else if parachuteScale < 1 {
            parachuteScale = min(1, parachuteScale + dt * 3)
        }
        // Pops open with a little overshoot, sways gently while gliding.
        let s = parachuteScale
        parachute.scale = SIMD3(repeating: s < 1 && !parachuteVanishing ? s * (1 + 0.15 * sin(s * .pi)) : s)
        // Hang upright even though the car tilts.
        let sway = simd_quatf(angle: sin(elapsed * 1.7) * 0.06, axis: [0, 0, 1])
        parachute.orientation = (rig?.root.orientation.inverse ?? simd_quatf(angle: 0, axis: [0, 1, 0])) * simd_quatf(angle: physics.heading, axis: [0, 1, 0]) * sway
    }

    // MARK: - Crashes

    private func crash(splash: Bool, message: String) {
        phase = .crashed
        crashes += 1
        crashTime = 0
        sinking = splash
        isNearEdge = false
        show(Banner(text: message, isGood: false), for: 2.4)
        guard let rig, let sceneRoot else { return }

        let center = SIMD3<Float>(physics.position.x, y + 1, physics.position.y)
        let blast = Entity()
        blast.position = splash ? [center.x, terrain.waterLevel ?? center.y, center.z] : center
        if splash {
            blast.addChild(Self.emitter(.splash))
        } else {
            rig.root.isEnabled = false
            blast.addChild(Self.emitter(.fire))
            blast.addChild(Self.emitter(.smoke))
            let flash = PointLight()
            flash.light.color = UIColor(red: 1, green: 0.6, blue: 0.2, alpha: 1)
            flash.light.intensity = 200_000
            flash.light.attenuationRadius = 40
            blast.addChild(flash)

            // Bits of the car fly in all directions.
            var rng = SeededRandom(seed: UInt64(crashes))
            let paint = car.paint.cgColor.components ?? [0.5, 0.5, 0.5]
            let materials = [TrackFactory.colorMaterial([Float(paint[0]), Float(paint[min(1, paint.count - 1)]), Float(paint[min(2, paint.count - 1)])], roughness: 0.4),
                             TrackFactory.colorMaterial([0.08, 0.08, 0.08], roughness: 0.8)]
            for i in 0..<14 {
                let size = SIMD3<Float>(rng.float(0.3...0.9), rng.float(0.1...0.4), rng.float(0.3...0.9))
                let piece = ModelEntity(mesh: .generateBox(size: size, cornerRadius: 0.04), materials: [materials[i % 2]])
                piece.position = center
                sceneRoot.addChild(piece)
                let direction = SIMD3<Float>(rng.float(-1...1), rng.float(0.6...1.6), rng.float(-1...1))
                debris.append((piece, direction * rng.float(6...12) + SIMD3(physics.velocity.x, 0, physics.velocity.y) * 0.3,
                               SIMD3(rng.float(-8...8), rng.float(-8...8), rng.float(-8...8))))
            }
            shake = 0.6
        }
        sceneRoot.addChild(blast)
        effect = blast
    }

    private func updateCrash(dt: Float) {
        crashTime += dt
        if sinking {
            // The car slowly goes under.
            y -= dt * 0.9
            physics.velocity *= max(0, 1 - 2 * dt)
            physics.position += physics.velocity * dt
        }
        if let flash = effect?.children.compactMap({ $0 as? PointLight }).first {
            flash.light.intensity = max(0, 200_000 * (1 - crashTime / 0.6))
        }
        for i in debris.indices {
            var piece = debris[i]
            piece.velocity.y -= 20 * dt
            var position = piece.entity.position + piece.velocity * dt
            let ground = terrain.height(position.x, position.z) + 0.15
            if position.y < ground {
                position.y = ground
                piece.velocity *= SIMD3(0.5, -0.3, 0.5)
                piece.spin *= 0.5
            }
            piece.entity.position = position
            let spin = length(piece.spin)
            if spin > 0.01 {
                piece.entity.orientation = simd_quatf(angle: spin * dt, axis: piece.spin / spin) * piece.entity.orientation
            }
            debris[i] = piece
        }
        if crashTime > 2.8 {
            // Start again at a safe spot from a few seconds earlier.
            let spot = safeSpots.last(where: { driveTime - $0.time > 2.5 }) ?? safeSpots.first
            phase = .driving
            respawn(at: spot?.position ?? terrain.start, heading: spot?.heading ?? terrain.startHeading)
        }
    }

    private func clearEffects() {
        effect?.removeFromParent()
        effect = nil
        for piece in debris { piece.entity.removeFromParent() }
        debris = []
    }

    private enum Effect { case fire, smoke, splash, puff }

    private static func emitter(_ kind: Effect) -> Entity {
        var emitter = ParticleEmitterComponent()
        emitter.timing = .once(warmUp: nil, emit: .init(duration: kind == .smoke ? 1.2 : 0.4))
        emitter.emitterShape = .sphere
        emitter.emitterShapeSize = [1.2, 1.2, 1.2]
        emitter.birthLocation = .volume
        emitter.birthDirection = .normal
        switch kind {
        case .fire:
            emitter.speed = 7
            emitter.speedVariation = 3
            emitter.mainEmitter.birthRate = 900
            emitter.mainEmitter.lifeSpan = 0.9
            emitter.mainEmitter.size = 0.7
            emitter.mainEmitter.sizeMultiplierAtEndOfLifespan = 2.5
            emitter.mainEmitter.dampingFactor = 2.5
            emitter.mainEmitter.acceleration = [0, 2, 0]
            emitter.mainEmitter.opacityCurve = .quickFadeInOut
            emitter.mainEmitter.blendMode = .additive
            emitter.mainEmitter.color = .evolving(start: .single(UIColor(red: 1, green: 0.85, blue: 0.3, alpha: 1)),
                                                  end: .single(UIColor(red: 0.9, green: 0.2, blue: 0.0, alpha: 0.6)))
        case .smoke:
            emitter.speed = 2.5
            emitter.speedVariation = 1
            emitter.mainEmitter.birthRate = 160
            emitter.mainEmitter.lifeSpan = 3
            emitter.mainEmitter.size = 1.2
            emitter.mainEmitter.sizeMultiplierAtEndOfLifespan = 4
            emitter.mainEmitter.dampingFactor = 1
            emitter.mainEmitter.acceleration = [0, 1.5, 0]
            emitter.mainEmitter.opacityCurve = .gradualFadeInOut
            emitter.mainEmitter.isLightingEnabled = true
            emitter.mainEmitter.color = .evolving(start: .single(UIColor(white: 0.2, alpha: 0.8)),
                                                  end: .single(UIColor(white: 0.45, alpha: 0)))
        case .puff:
            emitter.emitterShapeSize = [3, 1, 3]
            emitter.speed = 1.5
            emitter.speedVariation = 0.8
            emitter.mainEmitter.birthRate = 400
            emitter.mainEmitter.lifeSpan = 1.2
            emitter.mainEmitter.size = 0.6
            emitter.mainEmitter.sizeMultiplierAtEndOfLifespan = 3
            emitter.mainEmitter.dampingFactor = 2
            emitter.mainEmitter.opacityCurve = .gradualFadeInOut
            emitter.mainEmitter.isLightingEnabled = true
            emitter.mainEmitter.color = .evolving(start: .single(UIColor(white: 1, alpha: 0.85)),
                                                  end: .single(UIColor(white: 1, alpha: 0)))
        case .splash:
            emitter.emitterShape = .cylinder
            emitter.emitterShapeSize = [2.5, 0.2, 2.5]
            emitter.birthDirection = .world
            emitter.emissionDirection = [0, 1, 0]
            emitter.speed = 9
            emitter.speedVariation = 3
            emitter.mainEmitter.spreadingAngle = 0.5
            emitter.mainEmitter.birthRate = 700
            emitter.mainEmitter.lifeSpan = 1.4
            emitter.mainEmitter.size = 0.35
            emitter.mainEmitter.sizeMultiplierAtEndOfLifespan = 2
            emitter.mainEmitter.acceleration = [0, -12, 0]
            emitter.mainEmitter.opacityCurve = .linearFadeOut
            emitter.mainEmitter.isLightingEnabled = true
            emitter.mainEmitter.color = .evolving(start: .single(UIColor(white: 1, alpha: 0.9)),
                                                  end: .single(UIColor(red: 0.6, green: 0.85, blue: 1, alpha: 0)))
        }
        emitter.mainEmitter.lifeSpanVariation = 0.3
        emitter.mainEmitter.angularSpeedVariation = 2
        let entity = Entity()
        entity.components.set(emitter)
        return entity
    }

    // MARK: - Visuals

    /// Orientation that makes the car lie flat on the ground under it.
    private func groundTilt() -> simd_quatf {
        let p = physics.position
        let f = physics.forward * 1.5, l = -physics.right * 0.9
        func point(_ q: SIMD2<Float>) -> SIMD3<Float> { [q.x, terrain.height(at: q), q.y] }
        var forward = point(p + f) - point(p - f)
        var left = point(p + l) - point(p - l)
        // Don't tip over the edge of a cliff the car is standing next to.
        forward.y = min(max(forward.y, -2.5), 2.5)
        left.y = min(max(left.y, -1.5), 1.5)
        forward = normalize(forward)
        let up = normalize(cross(forward, left))
        let x = normalize(cross(up, forward))
        let yAxis = cross(forward, x)
        return simd_quatf(simd_float3x3(columns: (x, yAxis, forward)))
    }

    private func updateVisuals(dt: Float) {
        guard let rig else { return }
        if phase != .crashed || sinking {
            let target: simd_quatf
            if isAirborne {
                // Nose dips while falling.
                let dip = isParachuteOpen ? 0.05 : min(-verticalVelocity * 0.02, 0.5)
                target = simd_quatf(angle: physics.heading, axis: [0, 1, 0]) * simd_quatf(angle: dip, axis: [1, 0, 0])
            } else {
                target = groundTilt()
            }
            tilt = dt > 0 ? simd_slerp(tilt, target, 1 - exp(-10 * dt)) : target
            rig.root.position = [physics.position.x, y, physics.position.y]
            rig.root.orientation = tilt

            let roll = min(max(physics.lateralAcceleration * 0.01, -0.06), 0.06)
            let pitch = min(max(-physics.longitudinalAcceleration * 0.005, -0.04), 0.04)
            rig.body.orientation = simd_quatf(angle: pitch, axis: [1, 0, 0]) * simd_quatf(angle: roll, axis: [0, 0, 1])
            rig.body.position = [0, sin(elapsed * 31) * min(physics.speed / 25, 1) * 0.015, 0]
            for pivot in rig.steeringPivots {
                pivot.orientation = simd_quatf(angle: -physics.steerAngle, axis: [0, 1, 0])
            }
            wheelSpin += physics.forwardSpeed * dt / rig.wheelRadius
            for spinner in rig.wheelSpinners {
                spinner.orientation = simd_quatf(angle: wheelSpin, axis: [1, 0, 0])
            }
            if let dust = rig.dust, var emitter = dust.components[ParticleEmitterComponent.self] {
                let rate: Float = isAirborne || phase == .crashed ? 0 : min(physics.speed * 5 + physics.slip * 25, 300)
                if abs(rate - dustRate) > 4 || (rate == 0 && dustRate != 0) {
                    emitter.mainEmitter.birthRate = rate
                    dust.components.set(emitter)
                    dustRate = rate
                }
            }
        }

        updateParachute(dt: dt)
        if let jetFlames {
            jetFlames.isEnabled = isJetBurning
            if isJetBurning { jetFlames.scale = [1, 1, 0.8 + 0.4 * abs(sin(elapsed * 31))] }
        }

        coinSpin += dt * 3
        let coinRotation = simd_quatf(angle: coinSpin, axis: [0, 1, 0])
        for coin in coins where coin.entity.isEnabled {
            coin.entity.orientation = coinRotation
        }

        // Chase camera, always kept above the ground.
        if phase != .crashed {
            let delta = atan2(sin(physics.heading - cameraHeading), cos(physics.heading - cameraHeading))
            cameraHeading += delta * (dt > 0 ? 1 - exp(-3.5 * dt) : 1)
        }
        let desired = desiredCameraPosition()
        cameraPosition = dt > 0 ? simd_mix(cameraPosition, desired, SIMD3(repeating: 1 - exp(-6 * dt))) : desired
        shake = max(0, shake - dt * 0.8)
        let jitter = SIMD3<Float>(sin(elapsed * 53), sin(elapsed * 61), 0) * shake
        let carPosition = SIMD3<Float>(physics.position.x, y, physics.position.y)
        let forward = SIMD3<Float>(sin(cameraHeading), 0, cos(cameraHeading))
        camera.look(at: carPosition + forward * 3 + [0, isParachuteOpen ? 3 : 1.2, 0] + jitter, from: cameraPosition + jitter, relativeTo: nil)
    }

    private func desiredCameraPosition() -> SIMD3<Float> {
        let backward = -SIMD2<Float>(sin(cameraHeading), cos(cameraHeading))
        let distance: Float = phase == .crashed || isParachuteOpen ? 13 : (car.bodyStyle == .monster ? 10 : 8)
        let p = physics.position + backward * distance
        var ground = terrain.height(at: p)
        if let water = terrain.waterLevel { ground = max(ground, water) }
        let lift: Float = car.bodyStyle == .monster ? 4.2 : 3.2
        if isAirborne {
            // Falling: stay level with the car (higher under the parachute, so the canopy fits in).
            return [p.x, max(y + (isParachuteOpen ? 5.5 : lift), ground + 2.5), p.y]
        }
        // Uphill the camera stays low behind the car, so you look up the slope instead of down on the roof.
        return [p.x, max(ground + 2.5, min(y + lift, ground + 6)), p.y]
    }
}
