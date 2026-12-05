//
//  PizzaGame.swift
//  fabis-games
//
//  The pizza shop: the oven bakes by itself, the chef (and the waiter, if hired)
//  carry pizzas to the customers at the counter.
//  Room coordinates: x to the right, z towards the camera.
//

import Observation
import RealityKit
import SwiftUI

@Observable
final class PizzaGame {
    enum Phase: Equatable {
        case loading
        case open
        case closed
    }

    struct Banner: Equatable {
        let id = UUID()
        let text: String
        let isGood: Bool
    }

    /// What the chef should do next, shown as a hint.
    enum Task: Equatable {
        case fetch
        case waitForOven
        case deliver
        case waitForCustomers
    }

    static let coinsPerPizza = 10
    static let shiftLength: Double = 120
    static let ovenSlots = 3
    static let bakeTime: Float = 4.5
    static let patience: Float = 32

    private(set) var phase: Phase = .loading
    private(set) var pizzasServed = 0
    private(set) var customersLost = 0
    private(set) var coinsEarned = 0
    private(set) var timeLeft: Double = shiftLength

    /// Coins per pizza; the tip jar adds a bonus.
    var pizzaValue: Int { extras.contains(.tipJar) ? 15 : Self.coinsPerPizza }
    private var shiftDuration: Double { extras.contains(.longerShift) ? 180 : Self.shiftLength }
    private var patienceTime: Float { extras.contains(.jukebox) ? Self.patience * 1.5 : Self.patience }
    private(set) var task: Task = .fetch
    private(set) var banner: Banner?

    /// Joystick input: x = right, y = up on the screen (away from the camera).
    @ObservationIgnored var moveInput: SIMD2<Float> = .zero
    @ObservationIgnored var onCoins: ((Int) -> Void)?

    let extras: Set<PizzaExtra>
    private let layout: Layout

    init(extras: Set<PizzaExtra> = []) {
        self.extras = extras
        self.layout = Layout(big: extras.contains(.biggerRoom))
    }

    // MARK: - Layout

    /// Where everything stands; the bigger room is longer towards the camera.
    private struct Layout {
        let big: Bool
        let minX: Float = -5.6
        let maxX: Float = 3.15
        let minZ: Float = -3.9
        let maxZ: Float
        let ovenPosition = SIMD3<Float>(-3.8, 0, -3.5)
        let ovenPickup = SIMD2<Float>(-3.8, -1.7)
        let counterX: Float = 4.0
        let customerX: Float = 5.0
        let slotZ: [Float]
        let door = SIMD2<Float>(5.2, -5.5)
        let tables: [SIMD2<Float>]
        let counterLength: Float
        let counterCenterZ: Float
        /// Floor tiles cover z from -5 up to this value.
        let floorEndZ: Int
        let cameraPosition: SIMD3<Float>
        let cameraTarget: SIMD3<Float>
        let customerInterval: ClosedRange<Float>

        init(big: Bool) {
            self.big = big
            if big {
                maxZ = 7.2
                slotZ = [-2.0, -0.1, 1.8, 3.7, 5.6]
                tables = [[-2.6, 2.0], [0.3, -0.8], [0.6, 4.6], [-3.4, 5.6]]
                counterLength = 9.4
                counterCenterZ = 1.6
                floorEndZ = 9
                cameraPosition = [-0.8, 13, 15]
                cameraTarget = [-0.8, 0.4, 1.8]
                customerInterval = 2.5...5
            } else {
                maxZ = 4.2
                slotZ = [-2.0, 0, 2.0]
                tables = [[-2.6, 2.0], [0.3, -0.8]]
                counterLength = 6.6
                counterCenterZ = 0
                floorEndZ = 6
                cameraPosition = [-0.8, 9.5, 10.5]
                cameraTarget = [-0.8, 0.4, 0.3]
                customerInterval = 4...8
            }
        }
    }

    // MARK: - People

    /// Someone carrying pizzas: the chef (player) or the waiter (computer).
    private struct Worker {
        let rig: PersonRig
        var position: SIMD2<Float>
        var facing: Float = .pi
        var step: Float = 0
        var isMoving = false
        var carried: [Entity] = []
        let capacity: Int
        let speed: Float
        /// Where a helper waits when there's nothing to do.
        var home: SIMD2<Float> = [-0.5, 2.6]
        var name = "Koch"
    }

    private struct Customer {
        enum State { case walkingIn, waiting, leavingHappy, leavingSad }
        let rig: PersonRig
        let slot: Int
        var position: SIMD2<Float>
        var state: State = .walkingIn
        var patience: Float
        var stepPhase: Float = 0
        let wish: Entity
        let bar: Entity
        let fill: ModelEntity
    }

    /// Index 0 is always the chef; index 1 the waiter when hired.
    @ObservationIgnored private var workers: [Worker] = []
    /// An oven with its shelf of finished pizzas and a baking progress bar.
    private struct Oven {
        let position: SIMD3<Float>
        /// Where you stand to take a pizza.
        let pickup: SIMD2<Float>
        var ready = 0
        var progress: Float = 0
        var shelf: [Entity] = []
        var bar: ModelEntity?
    }

    @ObservationIgnored private var ovens: [Oven] = []
    /// Finished pizzas on all shelves.
    private var ovenReady: Int { ovens.reduce(0) { $0 + $1.ready } }
    /// Tables, moved a little when the second oven needs the space.
    private var tables: [SIMD2<Float>] {
        extras.contains(.secondOven) ? layout.tables.map { $0 == [0.3, -0.8] ? [0.0, 0.7] : $0 } : layout.tables
    }
    /// Bobs to the beat when bought.
    @ObservationIgnored private var musicBox: Entity?
    @ObservationIgnored private var customers: [Customer] = []
    @ObservationIgnored private var nextCustomerIn: Float = 1.5
    @ObservationIgnored private var customerCount = 0
    @ObservationIgnored private var sceneRoot = Entity()
    @ObservationIgnored private let camera = Entity()
    @ObservationIgnored private var subscription: EventSubscription?
    @ObservationIgnored private var bannerTime: Float = 0
    @ObservationIgnored private var elapsed: Float = 0
    @ObservationIgnored private var random = SeededRandom(seed: UInt64(Date().timeIntervalSince1970))

    private var bakeTime: Float { extras.contains(.turboOven) ? Self.bakeTime * 0.55 : Self.bakeTime }

    // MARK: - Setup

    func buildScene(in content: RealityViewCameraContent) async {
        content.add(await buildRoom())
        content.add(sceneRoot)

        let chef = PizzaModels.chef(withSkates: extras.contains(.rollerSkates), withTray: extras.contains(.bigTray))
        sceneRoot.addChild(chef.root)
        workers.append(Worker(rig: chef, position: [-0.5, 2.6], capacity: extras.contains(.bigTray) ? 2 : 1,
                              speed: extras.contains(.rollerSkates) ? 5.4 : 3.6))
        if extras.contains(.waiter) {
            let waiter = PizzaModels.waiter()
            sceneRoot.addChild(waiter.root)
            workers.append(Worker(rig: waiter, position: [2.6, -1.2], capacity: 1, speed: 2.4, home: [2.6, -1.2], name: "Kellner"))
        }
        if extras.contains(.waitress) {
            let waitress = PizzaModels.waiter(female: true)
            sceneRoot.addChild(waitress.root)
            workers.append(Worker(rig: waitress, position: [1.8, 1.0], capacity: 1, speed: 2.5, home: [1.8, 1.0], name: "Kellnerin"))
        }

        camera.components.set(PerspectiveCameraComponent(near: 0.1, far: 200, fieldOfViewInDegrees: 50))
        camera.look(at: layout.cameraTarget, from: layout.cameraPosition, relativeTo: nil)
        content.add(camera)

        let lamp = DirectionalLight()
        lamp.light.intensity = 3500
        lamp.light.color = UIColor(red: 1, green: 0.93, blue: 0.82, alpha: 1)
        lamp.shadow = DirectionalLightComponent.Shadow(maximumDistance: 35, depthBias: 1)
        lamp.look(at: .zero, from: [3, 10, 6], relativeTo: nil)
        content.add(lamp)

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
        for customer in customers { customer.rig.root.removeFromParent() }
        customers = []
        for index in workers.indices {
            for pizza in workers[index].carried { pizza.removeFromParent() }
            workers[index].carried = []
            workers[index].position = workers[index].home
            workers[index].facing = .pi
        }
        for index in ovens.indices {
            ovens[index].ready = 0
            ovens[index].progress = 0
        }
        nextCustomerIn = 1.5
        pizzasServed = 0
        customersLost = 0
        coinsEarned = 0
        timeLeft = shiftDuration
        banner = nil
        moveInput = .zero
        task = .waitForOven
        phase = .open
        updateVisuals()
    }

    // MARK: - Frame update

    private func update(dt rawDt: Float) {
        let dt = min(rawDt, 1 / 20)
        elapsed += dt
        guard phase != .loading else { return }

        if phase == .open {
            timeLeft = max(0, timeLeft - Double(dt))
            if timeLeft <= 0 {
                phase = .closed
            }
        }

        for index in workers.indices {
            let input = phase == .open ? (index == 0 ? moveInput : waiterInput(workers[index])) : .zero
            move(&workers[index], input: input, dt: dt)
        }
        keepWorkersApart()
        bake(dt: dt)
        updateCustomers(dt: dt)
        if phase == .open {
            for index in workers.indices { handleZones(for: index) }
        }
        updateTask()

        if banner != nil {
            bannerTime -= dt
            if bannerTime <= 0 { banner = nil }
        }
        updateVisuals()
    }

    /// The waiter fetches pizzas and brings them to the nearest waiting customer.
    private func waiterInput(_ waiter: Worker) -> SIMD2<Float> {
        let target: SIMD2<Float>
        if !waiter.carried.isEmpty {
            let waiting = customers.filter { $0.state == .waiting }.map { layout.slotZ[$0.slot] }
            let z = waiting.min(by: { abs($0 - waiter.position.y) < abs($1 - waiter.position.y) }) ?? layout.counterCenterZ
            target = [layout.counterX - 1.1, z]
        } else if let oven = ovens.filter({ $0.ready > 0 }).min(by: { distance($0.pickup, waiter.position) < distance($1.pickup, waiter.position) }) {
            target = oven.pickup + [0.6, 0.2]
        } else {
            target = waiter.home
        }
        let offset = target - waiter.position
        guard length(offset) > 0.25 else { return .zero }
        var direction = normalize(offset)

        // Walk around tables and other people instead of getting stuck on them.
        var obstacles: [(center: SIMD2<Float>, radius: Float)] = tables.map { ($0, 1.45) }
        obstacles += workers.filter { $0.position != waiter.position }.map { ($0.position, 0.7) }
        let side = SIMD2<Float>(-direction.y, direction.x)
        for obstacle in obstacles {
            let toObstacle = obstacle.center - waiter.position
            let distanceToObstacle = length(toObstacle)
            let reach = obstacle.radius + 1.0
            // Only obstacles ahead and closer than the target matter.
            guard distanceToObstacle < reach, dot(toObstacle, direction) > 0,
                  distanceToObstacle < length(offset) + obstacle.radius else { continue }
            let away: Float = dot(toObstacle, side) > 0 ? -1 : 1
            direction += side * away * (0.6 + 1.4 * (reach - distanceToObstacle) / reach)
        }
        direction = normalize(direction)
        // Joystick convention: y is "up on the screen" = −Z.
        return [direction.x, -direction.y]
    }

    private func move(_ worker: inout Worker, input: SIMD2<Float>, dt: Float) {
        // Screen up = away from the camera (−Z).
        var velocity = SIMD2<Float>(input.x, -input.y)
        if length(velocity) > 1 { velocity = normalize(velocity) }
        velocity *= worker.speed
        worker.position += velocity * dt
        worker.isMoving = length(velocity) > 0.1
        if worker.isMoving {
            worker.facing = atan2(velocity.x, velocity.y)
            worker.step += length(velocity) * dt * 3.5
        }

        // Walls, oven and tables block the way.
        worker.position.x = min(max(worker.position.x, layout.minX), layout.maxX)
        worker.position.y = min(max(worker.position.y, layout.minZ), layout.maxZ)
        for oven in ovens {
            worker.position = pushedOutOfBox(worker.position, minX: oven.position.x - 1.6, maxX: oven.position.x + 1.6,
                                             minZ: -4.6, maxZ: oven.position.z + 1.25)
        }
        for table in tables {
            let offset = worker.position - table
            let minimum: Float = 1.45
            if length(offset) < minimum, length(offset) > 0.001 {
                worker.position = table + normalize(offset) * minimum
            }
        }
    }

    private func keepWorkersApart() {
        // Only the helpers step aside, so the player never gets pushed around.
        for helper in workers.indices.dropFirst() {
            for other in workers.indices where other < helper {
                let offset = workers[helper].position - workers[other].position
                let distance = length(offset)
                if distance < 0.7, distance > 0.001 {
                    workers[helper].position = workers[other].position + normalize(offset) * 0.7
                }
            }
        }
    }

    private func pushedOutOfBox(_ p: SIMD2<Float>, minX: Float, maxX: Float, minZ: Float, maxZ: Float) -> SIMD2<Float> {
        guard p.x > minX, p.x < maxX, p.y > minZ, p.y < maxZ else { return p }
        // Leave on the side with the smallest overlap.
        let pushes: [(Float, SIMD2<Float>)] = [(p.x - minX, [minX, p.y]), (maxX - p.x, [maxX, p.y]),
                                               (p.y - minZ, [p.x, minZ]), (maxZ - p.y, [p.x, maxZ])]
        return pushes.min(by: { $0.0 < $1.0 })?.1 ?? p
    }

    /// The oven bakes one pizza after another while there's room on the shelf.
    private func bake(dt: Float) {
        for index in ovens.indices where ovens[index].ready < Self.ovenSlots {
            ovens[index].progress += dt / bakeTime
            if ovens[index].progress >= 1 {
                ovens[index].progress = 0
                ovens[index].ready += 1
            }
        }
    }

    private func handleZones(for index: Int) {
        // Pick up pizzas at an oven, as many as fit in the hands.
        while workers[index].carried.count < workers[index].capacity,
              let oven = ovens.indices.first(where: { ovens[$0].ready > 0 && distance(workers[index].position, ovens[$0].pickup) < 1.3 }) {
            ovens[oven].ready -= 1
            let pizza = PizzaModels.pizza()
            pizza.position = [0, Float(workers[index].carried.count) * 0.09, 0]
            workers[index].rig.hands.addChild(pizza)
            workers[index].carried.append(pizza)
        }

        // Hand the top pizza over to the nearest waiting customer (one per frame).
        let position = workers[index].position
        if let pizza = workers[index].carried.last, position.x > layout.counterX - 1.4 {
            let waiting = customers.indices.filter { customers[$0].state == .waiting }
            if let customer = waiting.min(by: { abs(layout.slotZ[customers[$0].slot] - position.y) < abs(layout.slotZ[customers[$1].slot] - position.y) }),
               abs(layout.slotZ[customers[customer].slot] - position.y) < 1.6 {
                pizza.removeFromParent()
                pizza.position = .zero
                customers[customer].rig.hands.addChild(pizza)
                customers[customer].state = .leavingHappy
                customers[customer].wish.isEnabled = false
                customers[customer].bar.isEnabled = false
                workers[index].carried.removeLast()
                pizzasServed += 1
                coinsEarned += pizzaValue
                onCoins?(pizzaValue)
                show(index == 0 ? "Danke! +\(pizzaValue)" : "\(workers[index].name): +\(pizzaValue)", good: true)
            }
        }
    }

    private func updateCustomers(dt: Float) {
        // New customers come in while the shop is open and a place at the counter is free.
        if phase == .open {
            nextCustomerIn -= dt
            let taken = Set(customers.filter { $0.state == .walkingIn || $0.state == .waiting }.map(\.slot))
            if nextCustomerIn <= 0, let free = (0..<layout.slotZ.count).filter({ !taken.contains($0) }).randomElement(using: &random) {
                spawnCustomer(slot: free)
                // The neon sign brings people in faster.
                nextCustomerIn = random.float(layout.customerInterval) * (extras.contains(.neonSign) ? 0.65 : 1)
            }
        }

        for index in customers.indices.reversed() {
            var customer = customers[index]
            let target: SIMD2<Float>
            switch customer.state {
            case .walkingIn:
                target = [layout.customerX, layout.slotZ[customer.slot]]
                if distance(customer.position, target) < 0.05 { customer.state = .waiting }
            case .waiting:
                target = customer.position
                if phase == .open {
                    customer.patience -= dt
                    if customer.patience <= 0 {
                        customer.state = .leavingSad
                        customer.wish.isEnabled = false
                        customer.bar.isEnabled = false
                        customersLost += 1
                        show("Kunde ist gegangen", good: false)
                    }
                }
            case .leavingHappy, .leavingSad:
                target = layout.door
            }

            let offset = target - customer.position
            let step = min(length(offset), 2.2 * dt)
            if step > 0.001 {
                let direction = normalize(offset)
                customer.position += direction * step
                customer.rig.root.orientation = simd_quatf(angle: atan2(direction.x, direction.y), axis: [0, 1, 0])
                customer.stepPhase += step * 3.5
            } else if customer.state == .waiting {
                // Face the counter while waiting.
                customer.rig.root.orientation = simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])
            }
            customer.rig.root.position = [customer.position.x, 0, customer.position.y]
            let swing = sin(customer.stepPhase) * 0.5
            for (legIndex, leg) in customer.rig.legs.enumerated() {
                leg.orientation = simd_quatf(angle: legIndex == 0 ? swing : -swing, axis: [1, 0, 0])
            }

            // Patience bar turns from green to red.
            let fraction = max(customer.patience / patienceTime, 0)
            customer.fill.scale = [max(fraction, 0.02), 1, 1]
            customer.fill.position = [-(1 - fraction) * 0.28, 0, 0.01]
            let color = UIColor(red: CGFloat(1 - fraction), green: CGFloat(fraction * 0.9), blue: 0.1, alpha: 1)
            customer.fill.model?.materials = [RingVisual.glowing(color, intensity: 0.8)]
            customer.wish.orientation = simd_quatf(angle: elapsed * 2, axis: [0, 1, 0])

            if customer.state == .leavingHappy || customer.state == .leavingSad, distance(customer.position, layout.door) < 0.1 {
                customer.rig.root.removeFromParent()
                customers.remove(at: index)
                continue
            }
            customers[index] = customer
        }
    }

    private func spawnCustomer(slot: Int) {
        let rig = PizzaModels.customer(seed: customerCount)
        customerCount += 1
        // A small pizza above the head shows what they want.
        let wish = PizzaModels.pizza()
        wish.scale = SIMD3(repeating: 0.6)
        wish.orientation = simd_quatf(angle: 0.5, axis: [1, 0, 0])
        rig.overhead.addChild(wish)
        let patience = PizzaModels.patienceBar()
        patience.bar.position = [0, -0.25, 0]
        rig.overhead.addChild(patience.bar)
        rig.root.position = [layout.door.x, 0, layout.door.y]
        sceneRoot.addChild(rig.root)
        customers.append(Customer(rig: rig, slot: slot, position: layout.door, patience: patienceTime,
                                  wish: wish, bar: patience.bar, fill: patience.fill))
    }

    private func updateTask() {
        guard let chef = workers.first else { return }
        let newTask: Task
        if !chef.carried.isEmpty {
            newTask = customers.contains(where: { $0.state == .waiting || $0.state == .walkingIn }) ? .deliver : .waitForCustomers
        } else {
            newTask = ovenReady > 0 ? .fetch : .waitForOven
        }
        if newTask != task { task = newTask }
    }

    private func show(_ text: String, good: Bool) {
        banner = Banner(text: text, isGood: good)
        bannerTime = 1.3
    }

    // MARK: - Visuals

    private func updateVisuals() {
        for worker in workers {
            worker.rig.root.position = [worker.position.x, 0, worker.position.y]
            worker.rig.root.orientation = simd_quatf(angle: worker.facing, axis: [0, 1, 0])
            let swing = worker.isMoving && phase == .open ? sin(worker.step) * 0.55 : 0
            for (index, leg) in worker.rig.legs.enumerated() {
                leg.orientation = simd_quatf(angle: index == 0 ? swing : -swing, axis: [1, 0, 0])
            }
        }
        for oven in ovens {
            for (index, pizza) in oven.shelf.enumerated() {
                pizza.isEnabled = index < oven.ready
            }
            if let bar = oven.bar {
                bar.isEnabled = oven.ready < Self.ovenSlots
                bar.scale = [max(oven.progress, 0.02), 1, 1]
                bar.position = [-(1 - oven.progress) * 0.6, 0, 0]
            }
        }
        musicBox?.scale = [1, 1 + abs(sin(elapsed * 6)) * 0.04, 1]

    }

    // MARK: - Room

    private func buildRoom() async -> Entity {
        let room = Entity()
        // Checkered tiles.
        var light = MeshBuilder()
        var dark = MeshBuilder()
        let tile: Float = 1
        for ix in -7..<7 {
            for iz in -5..<layout.floorEndZ {
                let x0 = Float(ix) * tile, z0 = Float(iz) * tile
                let corners: [SIMD3<Float>] = [[x0, 0, z0], [x0 + tile, 0, z0], [x0 + tile, 0, z0 + tile], [x0, 0, z0 + tile]]
                if (ix + iz).isMultiple(of: 2) {
                    light.addQuad(corners[0], corners[1], corners[2], corners[3], normal: [0, 1, 0])
                } else {
                    dark.addQuad(corners[0], corners[1], corners[2], corners[3], normal: [0, 1, 0])
                }
            }
        }
        if let entity = light.makeEntity(material: TrackFactory.colorMaterial([0.95, 0.92, 0.85], roughness: 0.4)) { room.addChild(entity) }
        if let entity = dark.makeEntity(material: TrackFactory.colorMaterial([0.75, 0.22, 0.18], roughness: 0.4)) { room.addChild(entity) }

        // Walls: back (with the entrance gap behind the counter), left and right.
        let wall = TrackFactory.colorMaterial([0.98, 0.9, 0.72], roughness: 0.9)
        let trim = TrackFactory.colorMaterial([0.35, 0.55, 0.3], roughness: 0.7)
        let floorEnd = Float(layout.floorEndZ)
        room.addChild(PizzaModels.box([11.6, 3.2, 0.3], corner: 0.02, wall, at: [-1.2, 1.6, -5.15]))
        room.addChild(PizzaModels.box([11.6, 0.4, 0.32], corner: 0.02, trim, at: [-1.2, 0.2, -5.15]))
        room.addChild(PizzaModels.box([2.6, 0.3, 0.3], corner: 0.02, trim, at: [5.85, 3.05, -5.15]))
        let leftLength = floorEnd + 5
        room.addChild(PizzaModels.box([0.3, 3.2, leftLength], corner: 0.02, wall, at: [-7.15, 1.6, -5 + leftLength / 2]))
        let rightLength = floorEnd + 2.6
        room.addChild(PizzaModels.box([0.3, 3.2, rightLength], corner: 0.02, wall, at: [7.15, 1.6, -2.6 + rightLength / 2]))
        // A sign above the oven.
        let sign = MeshResource.generateText("PIZZA", extrusionDepth: 0.08, font: .systemFont(ofSize: 0.7, weight: .black),
                                             containerFrame: .zero, alignment: .center, lineBreakMode: .byClipping)
        let signEntity = ModelEntity(mesh: sign, materials: [RingVisual.glowing(UIColor(red: 1, green: 0.3, blue: 0.1, alpha: 1), intensity: 1.2)])
        signEntity.position = [layout.ovenPosition.x + 2.4 - sign.bounds.center.x, 2.2, -4.95]
        room.addChild(signEntity)

        // Ovens with shelf pizzas and baking progress bars (the second one only when bought).
        var ovenPositions: [SIMD3<Float>] = [layout.ovenPosition]
        if extras.contains(.secondOven) { ovenPositions.append([1.0, 0, -3.5]) }
        ovens = []
        for position in ovenPositions {
            let ovenModel = PizzaModels.oven()
            ovenModel.position = position
            room.addChild(ovenModel)
            var oven = Oven(position: position, pickup: [position.x, -1.7])
            for i in 0..<Self.ovenSlots {
                let pizza = PizzaModels.pizza()
                pizza.position = position + [Float(i - 1) * 0.85, 1.13, 1.3]
                pizza.isEnabled = false
                room.addChild(pizza)
                oven.shelf.append(pizza)
            }
            let barBackground = PizzaModels.box([1.3, 0.14, 0.05], corner: 0.04, TrackFactory.colorMaterial([0.2, 0.2, 0.22], roughness: 0.6),
                                                at: position + [0, 3.0, 0.9])
            room.addChild(barBackground)
            let fill = ModelEntity(mesh: .generateBox(size: [1.2, 0.09, 0.06], cornerRadius: 0.03), materials: [RingVisual.glowing(.orange, intensity: 1)])
            barBackground.addChild(fill)
            oven.bar = fill
            ovens.append(oven)
        }

        // Counter, tables and some plants.
        let counter = PizzaModels.counter(length: layout.counterLength)
        counter.position = [layout.counterX, 0, layout.counterCenterZ]
        room.addChild(counter)

        // Bought decorations.
        if extras.contains(.tipJar) {
            let jar = PizzaModels.tipJar()
            jar.position = [layout.counterX, 1.08, layout.counterCenterZ + layout.counterLength / 2 - 0.5]
            room.addChild(jar)
        }
        if extras.contains(.jukebox) {
            let jukebox = PizzaModels.jukebox()
            jukebox.position = [-6.55, 0, -0.5]
            jukebox.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
            room.addChild(jukebox)
            musicBox = jukebox
        }
        if extras.contains(.neonSign) {
            let text = MeshResource.generateText("OFFEN", extrusionDepth: 0.06, font: .systemFont(ofSize: 0.45, weight: .black),
                                                 containerFrame: .zero, alignment: .center, lineBreakMode: .byClipping)
            let neon = ModelEntity(mesh: text, materials: [RingVisual.glowing(UIColor(red: 0.2, green: 1, blue: 0.5, alpha: 1), intensity: 2.5)])
            neon.position = [5.85 - text.bounds.center.x, 3.3, -5.0]
            room.addChild(neon)
        }
        for position in tables {
            let table = PizzaModels.table()
            table.position = [position.x, 0, position.y]
            room.addChild(table)
        }
        var leaves = MeshBuilder()
        var pots = MeshBuilder()
        for corner: SIMD2<Float> in [[-6.4, -4.4], [-6.4, layout.maxZ]] {
            pots.addCylinder(base: [corner.x, 0, corner.y], radius: 0.3, height: 0.5, segments: 10)
            var rng = SeededRandom(seed: UInt64(abs(corner.y) * 10))
            leaves.addRock(center: [corner.x, 0.95, corner.y], size: [0.5, 0.55, 0.5], rng: &rng)
        }
        if let entity = pots.makeEntity(material: TrackFactory.colorMaterial([0.7, 0.35, 0.2], roughness: 0.8)) { room.addChild(entity) }
        if let entity = leaves.makeEntity(material: TrackFactory.colorMaterial([0.2, 0.55, 0.2], roughness: 0.9)) { room.addChild(entity) }
        return room
    }
}
