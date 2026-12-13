//
//  IslandGame.swift
//  fabis-games
//
//  Gather resources on an island, build a vehicle part by part and travel to the
//  next island. The islands get further and further apart, and the ages change:
//  wood and a rowing boat, then metal and a steamship, then energy and a yacht –
//  and finally a rocket to the moon. An unfinished vehicle doesn't make it.
//

import Observation
import RealityKit
import SwiftUI

/// The ages of the island game; each island belongs to one.
enum IslandEra: Equatable {
    case wood
    case metal
    case energy
    case space
    case moon

    static let lastIsland = 15

    static func of(island number: Int) -> IslandEra {
        switch number {
        case ...4: .wood
        case 5...9: .metal
        case 10...14: .energy
        case lastIsland: .space
        default: .moon
        }
    }

    var resource: String {
        switch self {
        case .wood: "HOLZ"
        case .metal: "METALL"
        case .energy, .space, .moon: "ENERGIE"
        }
    }

    var vehicle: String {
        switch self {
        case .wood: "BOOT"
        case .metal: "SCHIFF"
        case .energy: "YACHT"
        case .space, .moon: "RAKETE"
        }
    }

    var vehicleName: String {
        switch self {
        case .wood: "Das Boot"
        case .metal: "Das Dampfschiff"
        case .energy: "Die Yacht"
        case .space, .moon: "Die Rakete"
        }
    }

    var actionTitle: String {
        switch self {
        case .wood: "HACKEN"
        case .metal: "ABBAUEN"
        case .energy, .space, .moon: "SAMMELN"
        }
    }

    var actionSymbol: String {
        switch self {
        case .wood: "tree.fill"
        case .metal: "hammer.fill"
        case .energy, .space, .moon: "bolt.fill"
        }
    }

    /// Units gained from one tree, rock or crystal.
    var yield: Int {
        switch self {
        case .wood: 1
        case .metal, .energy: 2
        case .space, .moon: 3
        }
    }

    var coinsPerNode: Int {
        switch self {
        case .wood: 2
        case .metal: 3
        case .energy, .space, .moon: 4
        }
    }

    /// Travel speed in m/s.
    var speed: Float {
        switch self {
        case .wood: 6
        case .metal: 9
        case .energy, .space, .moon: 13
        }
    }
}

/// One island in the chain (the last one is the moon, far up in space).
private struct Island {
    let number: Int
    let center: SIMD2<Float>
    let radius: Float
    var baseY: Float = 0

    var era: IslandEra { IslandEra.of(island: number) }

    /// Height of the ground: a flat dome with a sandy beach dipping into the water.
    func height(at p: SIMD2<Float>) -> Float {
        let d = distance(p, center)
        if era == .moon {
            return baseY + 1.6 - IslandGame.smoothstep(radius - 4, radius + 2, d) * 3
        }
        let wobble = 0.25 * sin(p.x * 0.35) * cos(p.y * 0.3)
        return baseY - 0.6 + 2.2 * IslandGame.smoothstep(radius + 1, radius * 0.5, d) + wobble * IslandGame.smoothstep(radius, radius * 0.6, d)
    }
}

/// A tree, ore rock or crystal; it comes back after a while.
private final class ResourceNode {
    enum State: Equatable {
        case standing(hits: Int)
        case falling(time: Float)
        case stump(time: Float)
    }

    let model: TreeModel
    let position: SIMD2<Float>
    let era: IslandEra
    var state: State = .standing(hits: 0)
    var fallDirection: Float = 0
    var shake: Float = 0

    init(model: TreeModel, position: SIMD2<Float>, era: IslandEra) {
        self.model = model
        self.position = position
        self.era = era
    }

    var isStanding: Bool {
        if case .standing = state { return true }
        return false
    }
}

@Observable
final class IslandGame {
    enum Phase: Equatable {
        case loading
        case playing
        case sailing
        case sinking
        /// The rocket flies up (and falls back if it isn't finished).
        case launching
        /// Black fade while travelling through space.
        case space
        case landing
        case onMoon
    }

    enum Task: Equatable {
        case gather
        case bring
        case travel
    }

    struct Banner: Equatable {
        let id = UUID()
        let text: String
        let isGood: Bool
    }

    static let hitsPerTree = 3
    static let coinsPerTree = 2
    static let moonBonus = 500
    static let recordKey = "islandRecord"

    // HUD state.
    private(set) var phase: Phase = .loading
    /// Number of the island you're on (1 = start, 16 = the moon).
    private(set) var islandNumber = 1
    private(set) var carried = 0
    private(set) var partsBuilt = 0
    private(set) var partsNeeded = 0
    private(set) var coinsEarned = 0
    private(set) var banner: Banner?
    private(set) var task: Task = .gather
    private(set) var isNearShipyard = false
    private(set) var canGather = false
    private(set) var record = UserDefaults.standard.integer(forKey: IslandGame.recordKey)

    var era: IslandEra { IslandEra.of(island: islandNumber) }

    /// Joystick: x = right, y = up on screen.
    @ObservationIgnored var moveInput: SIMD2<Float> = .zero
    @ObservationIgnored var onCoins: ((Int) -> Void)?

    @ObservationIgnored private var islands: [Island] = []
    @ObservationIgnored private var islandEntities: [Entity] = []
    @ObservationIgnored private var nodes: [[ResourceNode]] = []
    @ObservationIgnored private var root = Entity()
    @ObservationIgnored private var sea = Entity()
    @ObservationIgnored private var rig: LumberjackRig?
    @ObservationIgnored private var vehicle: BoatModel?
    @ObservationIgnored private var shipyardMarker: Entity?
    @ObservationIgnored private let camera = Entity()
    @ObservationIgnored private let sun = DirectionalLight()
    @ObservationIgnored private var subscription: EventSubscription?
    @ObservationIgnored private var random = SeededRandom(seed: 2027)

    // Player state.
    @ObservationIgnored private var position: SIMD2<Float> = .zero
    @ObservationIgnored private var facing: Float = .pi
    @ObservationIgnored private var step: Float = 0
    @ObservationIgnored private var isMoving = false
    @ObservationIgnored private var swingTime: Float = 0
    @ObservationIgnored private var unloadTimer: Float = 0

    // Trip.
    @ObservationIgnored private var tripStart: SIMD2<Float> = .zero
    @ObservationIgnored private var tripEnd: SIMD2<Float> = .zero
    @ObservationIgnored private var tripProgress: Float = 0
    @ObservationIgnored private var tripEra: IslandEra = .wood
    @ObservationIgnored private var sinkTime: Float = 0
    @ObservationIgnored private var rocketHeight: Float = 0
    @ObservationIgnored private var rocketSpeed: Float = 0
    @ObservationIgnored private var rocketTilt: Float = 0
    @ObservationIgnored private var spaceTime: Float = 0

    @ObservationIgnored private var elapsed: Float = 0
    @ObservationIgnored private var bannerTime: Float = 0
    @ObservationIgnored private var cameraPosition: SIMD3<Float> = .zero
    @ObservationIgnored private var cameraTarget: SIMD3<Float> = .zero

    private var current: Island { islands[islandNumber - 1] }
    private var next: Island { islands[islandNumber] }

    /// Water between island `number` and the next one; it grows with every island.
    static func gap(after number: Int) -> Float { 22 + Float(number) * 14 }

    /// Parts needed to build the vehicle that leaves island `number`.
    static func partsNeeded(on number: Int) -> Int {
        switch IslandEra.of(island: number) {
        case .wood: 4 + number * 2
        case .metal: 10 + (number - 5) * 2
        case .energy: 12 + (number - 10) * 2
        case .space, .moon: 30
        }
    }

    // MARK: - Setup

    func buildScene(in content: RealityViewCameraContent) async {
        content.add(root)
        sea = makeSea()
        root.addChild(sea)
        let rig = IslandModels.lumberjack()
        root.addChild(rig.root)
        self.rig = rig

        camera.components.set(PerspectiveCameraComponent(near: 0.1, far: 2000, fieldOfViewInDegrees: 55))
        content.add(camera)
        sun.light.intensity = 3800
        sun.light.color = UIColor(red: 1, green: 0.96, blue: 0.88, alpha: 1)
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 45, depthBias: 1.5)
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
        start(at: 1)
    }

    /// Starts on island `number` (later islands are only used for testing).
    func start(at number: Int) {
        for entity in islandEntities { entity.removeFromParent() }
        islandEntities = []
        islands = []
        nodes = []
        random = SeededRandom(seed: 2027)
        islandNumber = number
        carried = 0
        coinsEarned = 0
        banner = nil
        for _ in 0..<min(number + 2, IslandEra.lastIsland) { addIsland() }
        setUpShipyard()
        position = current.center + [0, 3]
        facing = .pi
        phase = .playing
        sea.isEnabled = true
        cameraPosition = desiredCameraPosition()
        cameraTarget = position3D + [0, 0.8, -2]
        updateVisuals(dt: 0)
    }

    // MARK: - Islands

    private func addIsland() {
        let number = islands.count + 1
        let radius = random.float(13...17) + min(Float(number), 6) * 0.3
        let center: SIMD2<Float>
        if let last = islands.last {
            // Each island lies further away (screen up = −Z), slightly to the side.
            center = last.center + [random.float(-12...12), -(last.radius + Self.gap(after: number - 1) + radius)]
        } else {
            center = .zero
        }
        let island = Island(number: number, center: center, radius: radius)
        islands.append(island)

        let entity = Entity()
        entity.addChild(makeGround(for: island))
        let era = island.era
        // Enough for the vehicle, plus a few spare.
        var list: [ResourceNode] = []
        let wanted = (Self.partsNeeded(on: number) + era.yield - 1) / era.yield + 5
        let launchArea = center + [0, -radius * 0.45]
        var attempts = 0
        while list.count < wanted, attempts < 600 {
            attempts += 1
            let angle = random.float(0...(2 * .pi))
            let d = random.float(2...(radius * 0.72))
            let p = center + SIMD2(cos(angle), sin(angle)) * d
            guard !list.contains(where: { distance($0.position, p) < 2.6 }), distance(p, center + [0, 3]) > 2 else { continue }
            if era == .space, distance(p, launchArea) < 7 { continue }
            let model: TreeModel = switch era {
            case .wood: IslandModels.tree(rng: &random)
            case .metal: IslandModels.oreRock(rng: &random)
            case .energy, .space, .moon: IslandModels.crystal(rng: &random)
            }
            model.root.position = [p.x, island.height(at: p) - 0.1, p.y]
            model.root.orientation = simd_quatf(angle: random.float(0...6), axis: [0, 1, 0])
            entity.addChild(model.root)
            list.append(ResourceNode(model: model, position: p, era: era))
        }
        // A few palms for decoration on the later islands.
        if era != .wood {
            for _ in 0..<4 {
                let angle = random.float(0...(2 * .pi))
                let p = center + SIMD2(cos(angle), sin(angle)) * radius * 0.85
                let palm = IslandModels.tree(rng: &random)
                palm.root.position = [p.x, island.height(at: p) - 0.1, p.y]
                palm.root.scale = SIMD3(repeating: 0.8)
                entity.addChild(palm.root)
            }
        }
        nodes.append(list)
        root.addChild(entity)
        islandEntities.append(entity)
    }

    private func makeGround(for island: Island) -> Entity {
        var sand = MeshBuilder()
        var grass = MeshBuilder()
        let rings = 16
        let segments = 48
        let outer = island.radius + 6
        func point(_ ring: Int, _ segment: Int) -> SIMD3<Float> {
            let d = outer * Float(ring) / Float(rings)
            let angle = Float(segment) / Float(segments) * 2 * .pi
            let p = island.center + SIMD2(cos(angle), sin(angle)) * d
            return [p.x, island.height(at: p), p.y]
        }
        for ring in 0..<rings {
            for segment in 0..<segments {
                let p0 = point(ring, segment), p1 = point(ring, segment + 1)
                let p2 = point(ring + 1, segment + 1), p3 = point(ring + 1, segment)
                // Diagonals also work for the triangles in the middle, where two corners coincide.
                let normal = normalize(cross(p2 - p0, p3 - p1))
                let up = normal.y < 0 ? -normal : normal
                if (p0.y + p1.y + p2.y + p3.y) / 4 - island.baseY > 0.9 {
                    grass.addQuad(p0, p1, p2, p3, normal: up)
                } else {
                    sand.addQuad(p0, p1, p2, p3, normal: up)
                }
            }
        }
        let colors: (SIMD3<Float>, SIMD3<Float>) = switch island.era {
        case .wood: ([0.93, 0.83, 0.6], [0.3, 0.6, 0.2])
        case .metal: ([0.8, 0.74, 0.6], [0.45, 0.5, 0.35])
        case .energy: ([0.9, 0.86, 0.8], [0.25, 0.55, 0.5])
        case .space: ([0.9, 0.86, 0.8], [0.55, 0.57, 0.6])
        case .moon: ([0.55, 0.55, 0.57], [0.62, 0.62, 0.64])
        }
        let ground = Entity()
        if let entity = sand.makeEntity(material: TrackFactory.colorMaterial(colors.0, roughness: 0.95)) { ground.addChild(entity) }
        if let entity = grass.makeEntity(material: TrackFactory.colorMaterial(colors.1, roughness: 0.95)) { ground.addChild(entity) }
        return ground
    }

    private func makeSea() -> Entity {
        let sea = Entity()
        var water = PhysicallyBasedMaterial()
        water.baseColor = .init(tint: UIColor(red: 0.05, green: 0.5, blue: 0.62, alpha: 1))
        water.roughness = .init(floatLiteral: 0.08)
        water.clearcoat = .init(floatLiteral: 1)
        water.blending = .transparent(opacity: .init(floatLiteral: 0.8))
        sea.addChild(ModelEntity(mesh: .generatePlane(width: 3000, depth: 3000), materials: [water]))
        let floor = ModelEntity(mesh: .generatePlane(width: 3000, depth: 3000),
                                materials: [TrackFactory.colorMaterial([0.75, 0.68, 0.48], roughness: 1)])
        floor.position = [0, -3, 0]
        sea.addChild(floor)
        return sea
    }

    /// Direction from the current island towards the next one.
    private var towardsNext: SIMD2<Float> {
        islandNumber < islands.count ? normalize(next.center - current.center) : [0, -1]
    }

    /// Where the resources are dropped off.
    private var shipyard: SIMD2<Float> {
        era == .space ? current.center + [0, -current.radius * 0.2] : current.center + towardsNext * (current.radius - 1.5)
    }

    /// Where the vehicle is built: in the water, or on the launch pad for the rocket.
    private var boatSpot: SIMD2<Float> {
        era == .space ? current.center + [0, -current.radius * 0.45] : current.center + towardsNext * (current.radius + 2.6)
    }

    private func setUpShipyard() {
        vehicle?.root.removeFromParent()
        shipyardMarker?.removeFromParent()
        partsNeeded = Self.partsNeeded(on: islandNumber)
        partsBuilt = 0
        let vehicle: BoatModel = switch era {
        case .wood: IslandModels.boat(plankCount: partsNeeded)
        case .metal: IslandModels.steamship(partCount: partsNeeded)
        case .energy: IslandModels.yacht(partCount: partsNeeded)
        case .space, .moon: IslandModels.rocket(partCount: partsNeeded)
        }
        vehicle.root.orientation = simd_quatf(angle: atan2(towardsNext.x, towardsNext.y), axis: [0, 1, 0])
        root.addChild(vehicle.root)
        self.vehicle = vehicle
        updateCarriedLook()

        // A glowing ring marks where to bring the resources; ships get a jetty, the rocket a launch pad.
        let marker = Entity()
        let ring = ModelEntity(mesh: .generateCylinder(height: 0.3, radius: 1.8), materials: [RingVisual.glowing(UIColor(red: 1, green: 0.8, blue: 0.2, alpha: 1), intensity: 0.4)])
        marker.addChild(ring)
        let along = boatSpot - shipyard
        if era == .space {
            let pad = ModelEntity(mesh: .generateCylinder(height: 0.5, radius: 3.2), materials: [TrackFactory.colorMaterial([0.5, 0.5, 0.52], roughness: 0.7)])
            pad.position = [along.x, 0.1, along.y]
            marker.addChild(pad)
        } else {
            let jettyLength = length(along) + 1
            let jetty = ModelEntity(mesh: .generateBox(size: [1.4, 0.15, jettyLength], cornerRadius: 0.03), materials: [IslandModels.wood])
            jetty.orientation = simd_quatf(angle: atan2(along.x, along.y), axis: [0, 1, 0])
            jetty.position = [along.x / 2, 0.3, along.y / 2]
            marker.addChild(jetty)
            for t: Float in [0.35, 0.7, 1] {
                for side: Float in [-0.6, 0.6] {
                    let perpendicular = SIMD2<Float>(along.y, -along.x) / max(length(along), 0.01) * side
                    let spot = along * t + perpendicular
                    let pole = ModelEntity(mesh: .generateCylinder(height: 1.8, radius: 0.08), materials: [IslandModels.darkWood])
                    pole.position = [spot.x, -0.4, spot.y]
                    marker.addChild(pole)
                }
            }
        }
        marker.position = [shipyard.x, current.height(at: shipyard) - 0.1, shipyard.y]
        root.addChild(marker)
        shipyardMarker = marker
    }

    /// Logs, metal bars or energy cells on the lumberjack's back.
    private func updateCarriedLook() {
        guard let rig else { return }
        let material: any RealityKit.Material = switch era {
        case .wood: IslandModels.wood
        case .metal: TrackFactory.colorMaterial([0.7, 0.72, 0.75], roughness: 0.25, metallic: 1)
        case .energy, .space, .moon: IslandModels.energyMaterial
        }
        for log in rig.logs {
            (log as? ModelEntity)?.model?.materials = [material]
        }
    }

    // MARK: - Actions

    /// Swings the axe at the nearest tree, rock or crystal.
    func gather() {
        guard phase == .playing, swingTime <= 0, let node = nearestNode() else { return }
        swingTime = 0.35
        let offset = node.position - position
        facing = atan2(offset.x, offset.y)
        guard case .standing(let hits) = node.state else { return }
        node.shake = 0.3
        if hits + 1 >= Self.hitsPerTree {
            node.state = .falling(time: 0)
            node.fallDirection = facing
            carried += node.era.yield
            coinsEarned += node.era.coinsPerNode
            onCoins?(node.era.coinsPerNode)
        } else {
            node.state = .standing(hits: hits + 1)
        }
    }

    /// Sets off with the vehicle, finished or not.
    func setSail() {
        guard phase == .playing, isNearShipyard, partsBuilt > 0 else { return }
        tripEra = era
        isNearShipyard = false
        shipyardMarker?.isEnabled = false
        if era == .space {
            phase = .launching
            rocketHeight = 0
            rocketSpeed = 0
            rocketTilt = 0
            vehicle?.flame?.isEnabled = true
            return
        }
        phase = .sailing
        tripStart = boatSpot
        tripEnd = next.center - towardsNext * (next.radius + 1.5)
        tripProgress = 0
    }

    private func nearestNode() -> ResourceNode? {
        guard islandNumber <= nodes.count else { return nil }
        return nodes[islandNumber - 1]
            .filter { $0.isStanding && distance($0.position, position) < 2.4 }
            .min { distance($0.position, position) < distance($1.position, position) }
    }

    // MARK: - Frame update

    private func update(dt rawDt: Float) {
        let dt = min(rawDt, 1 / 20)
        elapsed += dt
        switch phase {
        case .loading:
            return
        case .playing, .onMoon:
            walk(dt: dt)
            if phase == .playing { unloadResources(dt: dt) }
        case .sailing:
            sail(dt: dt)
        case .sinking:
            sink(dt: dt)
        case .launching:
            launch(dt: dt)
        case .space:
            flyThroughSpace(dt: dt)
        case .landing:
            land(dt: dt)
        }
        updateNodes(dt: dt)
        swingTime = max(0, swingTime - dt)

        let possible = phase == .playing && nearestNode() != nil
        if possible != canGather { canGather = possible }
        let newTask: Task = partsBuilt >= partsNeeded ? .travel : (carried > 0 ? .bring : .gather)
        if newTask != task { task = newTask }
        if banner != nil {
            bannerTime -= dt
            if bannerTime <= 0 { banner = nil }
        }
        updateVisuals(dt: dt)
    }

    private func walk(dt: Float) {
        // Screen up = away from the camera (−Z). Light steps on the moon.
        var velocity = SIMD2<Float>(moveInput.x, -moveInput.y)
        if length(velocity) > 1 { velocity = normalize(velocity) }
        velocity *= 4.5
        position += velocity * dt
        isMoving = length(velocity) > 0.2
        if isMoving {
            facing = atan2(velocity.x, velocity.y)
            step += length(velocity) * dt * (phase == .onMoon ? 2 : 3.2)
        }
        // Stay on the island and don't walk through trees or rocks.
        let offset = position - current.center
        let limit = current.radius - 0.5
        if length(offset) > limit { position = current.center + normalize(offset) * limit }
        if islandNumber <= nodes.count {
            for node in nodes[islandNumber - 1] where node.isStanding {
                let away = position - node.position
                let d = length(away)
                let minimum: Float = node.era == .wood ? 0.75 : 1.4
                if d < minimum, d > 0.001 { position = node.position + away / d * minimum }
            }
        }
        if era == .space || phase == .onMoon {
            // Don't walk into the rocket.
            let pad = phase == .onMoon ? current.center : boatSpot
            let away = position - pad
            if length(away) < 3.4, length(away) > 0.001 { position = pad + normalize(away) * 3.4 }
        }
        let near = phase == .playing && distance(position, shipyard) < 3.2
        if near != isNearShipyard { isNearShipyard = near }
    }

    /// At the shipyard the carried resources turn into parts, one after another.
    private func unloadResources(dt: Float) {
        guard isNearShipyard, carried > 0, partsBuilt < partsNeeded else {
            unloadTimer = 0
            return
        }
        unloadTimer += dt
        if unloadTimer > 0.25 {
            unloadTimer = 0
            carried -= 1
            partsBuilt += 1
            vehicle?.show(planksBuilt: partsBuilt)
            if partsBuilt == partsNeeded {
                show("\(era.vehicleName) ist fertig!", good: true, for: 2)
            }
        }
    }

    private func sail(dt: Float) {
        let total = distance(tripStart, tripEnd)
        tripProgress += dt * tripEra.speed / total
        // An unfinished vehicle only gets as far as it is built.
        let reach = Float(partsBuilt) / Float(partsNeeded)
        if reach < 1, tripProgress >= reach * 0.92 {
            phase = .sinking
            sinkTime = 0
            show("Blubb! Es fehlten \(partsNeeded - partsBuilt) Teile.", good: false, for: 3)
            return
        }
        if tripProgress >= 1 {
            arrive(at: tripEnd + normalize(tripEnd - tripStart) * 3)
        }
    }

    private func arrive(at spot: SIMD2<Float>) {
        islandNumber += 1
        let bonus = era == .moon ? Self.moonBonus : 10 * islandNumber
        coinsEarned += bonus
        onCoins?(bonus)
        if islandNumber > record {
            record = islandNumber
            UserDefaults.standard.set(record, forKey: Self.recordKey)
        }
        position = spot
        if era == .moon {
            vehicle?.flame?.isEnabled = false
            phase = .onMoon
            show("Du bist auf dem Mond! +\(bonus)", good: true, for: 4)
            return
        }
        let newEra = era != IslandEra.of(island: islandNumber - 1)
        show(newEra ? "Insel \(islandNumber): Neue Zeit – \(era.resource.capitalized)! +\(bonus)" : "Insel \(islandNumber) erreicht! +\(bonus)",
             good: true, for: 2.8)
        if islands.count < min(islandNumber + 2, IslandEra.lastIsland) { addIsland() }
        setUpShipyard()
        shipyardMarker?.isEnabled = true
        phase = .playing
    }

    private func sink(dt: Float) {
        sinkTime += dt
        if sinkTime > 3.2 {
            // Swam back: the parts are lost.
            position = shipyard
            facing = atan2(-towardsNext.x, -towardsNext.y)
            setUpShipyard()
            shipyardMarker?.isEnabled = true
            phase = .playing
        }
    }

    // MARK: - Rocket and moon

    private func launch(dt: Float) {
        let reach = Float(partsBuilt) / Float(partsNeeded)
        if reach >= 1 {
            rocketSpeed += 9 * dt
            rocketHeight += rocketSpeed * dt
            if rocketHeight > 260 {
                phase = .space
                spaceTime = 0
            }
        } else if rocketHeight < 70 * reach, rocketTilt == 0 {
            rocketSpeed += 7 * dt
            rocketHeight += rocketSpeed * dt
        } else {
            // Out of power: it tips over and falls into the sea.
            if rocketTilt == 0 {
                show("Die Rakete war nicht fertig! Es fehlten \(partsNeeded - partsBuilt) Teile.", good: false, for: 3)
                vehicle?.flame?.isEnabled = false
            }
            rocketTilt = min(rocketTilt + dt * 0.8, 2.2)
            rocketSpeed -= 20 * dt
            rocketHeight += rocketSpeed * dt
            if rocketHeight < -6 {
                phase = .sinking
                sinkTime = 1.5
            }
        }
    }

    private func flyThroughSpace(dt: Float) {
        spaceTime += dt
        // Build the moon while the screen is black, then come in to land.
        if spaceTime > 1.2, islands.count == IslandEra.lastIsland {
            sea.isEnabled = false
            let moonCenter = current.center
            var moon = Island(number: IslandEra.lastIsland + 1, center: moonCenter, radius: 40)
            moon.baseY = 3000
            islands.append(moon)
            nodes.append([])
            let scene = Entity()
            scene.addChild(makeGround(for: moon))
            scene.addChild(IslandModels.moonScene(center: [moonCenter.x, moon.baseY, moonCenter.y], radius: 40))
            root.addChild(scene)
            islandEntities.append(scene)
            rocketHeight = 60
            rocketSpeed = -14
        }
        if spaceTime > 2.4 {
            phase = .landing
        }
    }

    private func land(dt: Float) {
        // Brake more and more towards the ground, touching down gently.
        rocketSpeed = -max(2.5, rocketHeight * 0.45)
        rocketHeight += rocketSpeed * dt
        if rocketHeight <= 0 {
            rocketHeight = 0
            let moon = islands[islands.count - 1]
            arrive(at: moon.center + [3.5, 4])
        }
    }

    private func updateNodes(dt: Float) {
        for node in nodes.joined() {
            switch node.state {
            case .standing:
                node.shake = max(0, node.shake - dt)
                node.model.pivot.orientation = simd_quatf(angle: sin(node.shake * 40) * node.shake * 0.15, axis: [1, 0, 0])
                node.model.pivot.scale = SIMD3(repeating: min(1, node.model.pivot.scale.x + dt * 0.6))
            case .falling(let time):
                let t = time + dt
                if node.era == .wood {
                    // Trees tip over away from the lumberjack, then shrink away.
                    let fall = min(t / 0.9, 1)
                    let tip = simd_quatf(angle: node.fallDirection, axis: [0, 1, 0]) * simd_quatf(angle: fall * fall * .pi / 2, axis: [1, 0, 0])
                    node.model.pivot.orientation = node.model.root.orientation.inverse * tip
                    if t > 1.2 { node.model.pivot.scale = SIMD3(repeating: max(0.01, 1 - (t - 1.2) * 2.5)) }
                } else {
                    // Rocks crumble and crystals pop: spin and shrink.
                    node.model.pivot.orientation = simd_quatf(angle: t * 6, axis: [0, 1, 0])
                    node.model.pivot.scale = SIMD3(repeating: max(0.01, 1 - t / 1.4))
                    node.model.pivot.position.y = node.era == .metal ? 0 : t * 1.2
                }
                node.model.stump.isEnabled = true
                if t > 1.6 {
                    node.model.pivot.isEnabled = false
                    node.model.pivot.position.y = 0
                    node.state = .stump(time: 0)
                } else {
                    node.state = .falling(time: t)
                }
            case .stump(let time):
                // It grows back after a while.
                if time + dt > 25 {
                    node.model.pivot.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
                    node.model.pivot.scale = SIMD3(repeating: 0.05)
                    node.model.pivot.isEnabled = true
                    node.model.stump.isEnabled = false
                    node.state = .standing(hits: 0)
                } else {
                    node.state = .stump(time: time + dt)
                }
            }
        }
    }

    private func show(_ text: String, good: Bool, for duration: Float) {
        banner = Banner(text: text, isGood: good)
        bannerTime = duration
    }

    // MARK: - Visuals

    private var position3D: SIMD3<Float> { [position.x, current.height(at: position), position.y] }

    private func updateVisuals(dt: Float) {
        guard let rig, let vehicle else { return }
        var playerPosition = position3D
        rig.root.isEnabled = true
        let rocketTrip = tripEra == .space

        switch phase {
        case .sailing, .sinking where !rocketTrip:
            let p = simd_mix(tripStart, tripEnd, SIMD2(repeating: min(tripProgress, 1)))
            let heading = atan2(tripEnd.x - tripStart.x, tripEnd.y - tripStart.y)
            var y: Float = -0.05 + sin(elapsed * 2.2) * 0.08
            var tilt = simd_quatf(angle: sin(elapsed * 1.7) * 0.04, axis: [0, 0, 1])
            if phase == .sinking {
                // Water comes in: the vehicle tips and goes under, the lumberjack swims.
                y -= min(sinkTime * 0.9, 3)
                tilt = simd_quatf(angle: min(sinkTime * 0.25, 0.5), axis: [1, 0, 0]) * tilt
            }
            vehicle.root.position = [p.x, y, p.y]
            vehicle.root.orientation = simd_quatf(angle: heading, axis: [0, 1, 0]) * tilt
            vehicle.root.isEnabled = !(phase == .sinking && sinkTime > 3)
            let deck: Float = tripEra == .wood ? 0.2 : 0.95
            playerPosition = phase == .sinking && sinkTime > 0.8
                ? [p.x + 1.6, -1.2 + sin(elapsed * 4) * 0.08, p.y]
                : [p.x, y + deck, p.y + (tripEra == .wood ? 0 : 1.2)]
            facing = heading
            isMoving = false
        case .launching, .space, .landing, .sinking:
            // The rocket with the lumberjack inside.
            let pad = phase == .landing ? islands[islands.count - 1].center : boatSpot
            let base: Float = phase == .landing ? islands[islands.count - 1].height(at: pad) : current.height(at: pad) + 0.35
            let fallOffset = SIMD2<Float>(0, -rocketTilt * 12)
            vehicle.root.position = [pad.x + fallOffset.x, base + rocketHeight, pad.y + fallOffset.y]
            vehicle.root.orientation = simd_quatf(angle: -rocketTilt, axis: [1, 0, 0])
            vehicle.root.isEnabled = phase != .sinking
            vehicle.flame?.scale = [1, 0.8 + 0.4 * abs(sin(elapsed * 30)), 1]
            rig.root.isEnabled = phase == .sinking
            playerPosition = phase == .sinking ? [pad.x + 2, -1.2 + sin(elapsed * 4) * 0.08, pad.y - 25] : vehicle.root.position
        case .playing, .onMoon, .loading:
            if era == .space || phase == .onMoon {
                let pad = phase == .onMoon ? current.center : boatSpot
                let base = phase == .onMoon ? current.height(at: pad) : current.height(at: pad) + 0.35
                vehicle.root.position = [pad.x, base, pad.y]
                vehicle.root.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
            } else {
                vehicle.root.position = [boatSpot.x, -0.05 + sin(elapsed * 2.2) * 0.05, boatSpot.y]
            }
            vehicle.root.isEnabled = true
        }

        rig.root.position = playerPosition
        rig.root.orientation = simd_quatf(angle: facing, axis: [0, 1, 0])
        let swing = isMoving ? sin(step) * 0.55 : 0
        for (index, leg) in rig.legs.enumerated() {
            leg.orientation = simd_quatf(angle: index == 0 ? swing : -swing, axis: [1, 0, 0])
        }
        // Tool up, then down onto the target.
        let chopAngle: Float = swingTime > 0 ? (swingTime > 0.2 ? -1.6 : 0.6) : -0.3
        rig.axeArm.orientation = simd_quatf(angle: chopAngle, axis: [1, 0, 0])
        for (index, log) in rig.logs.enumerated() {
            log.isEnabled = index < carried
        }

        sea.position = [playerPosition.x, 0, playerPosition.z]
        shipyardMarker?.children.first?.scale = [1 + sin(elapsed * 3) * 0.05, 1, 1 + sin(elapsed * 3) * 0.05]

        let desired = desiredCameraPosition()
        let follow: Float = phase == .launching || phase == .landing ? 10 : 4
        cameraPosition = dt > 0 ? simd_mix(cameraPosition, desired, SIMD3(repeating: 1 - exp(-follow * dt))) : desired
        let target: SIMD3<Float> = switch phase {
        case .playing, .onMoon, .loading: playerPosition + [0, 0.8, -2]
        case .launching, .space, .landing: vehicle.root.position + [0, 6, 0]
        case .sailing, .sinking: playerPosition + [0, 0, -6]
        }
        cameraTarget = dt > 0 ? simd_mix(cameraTarget, target, SIMD3(repeating: 1 - exp(-follow * dt))) : target
        camera.look(at: cameraTarget, from: cameraPosition, relativeTo: nil)
    }

    private func desiredCameraPosition() -> SIMD3<Float> {
        switch phase {
        case .sailing, .sinking:
            if tripEra == .space {
                return [boatSpot.x, 14, boatSpot.y + 30]
            }
            let p = simd_mix(tripStart, tripEnd, SIMD2(repeating: min(tripProgress, 1)))
            return [p.x, 15, p.y + 16]
        case .launching, .space, .landing:
            let rocket = vehicle?.root.position ?? .zero
            return [rocket.x + 6, rocket.y + 8, rocket.z + 24]
        case .playing, .onMoon, .loading:
            let ground = islandNumber <= islands.count ? current.height(at: position) : 0
            return [position.x, ground + 11, position.y + 12]
        }
    }

    static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }
}
