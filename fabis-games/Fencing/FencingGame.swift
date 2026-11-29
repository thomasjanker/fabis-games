//
//  FencingGame.swift
//  fabis-games
//
//  A duel on a round platform. Hits push the other fencer back;
//  whoever falls off the platform loses.
//

import Observation
import RealityKit
import SwiftUI

/// One fencer's state on the platform.
struct Fencer {
    enum Action: Equatable {
        case ready
        /// Raising the sword before the lunge (long for the computer so the player can react).
        case windUp(remaining: Float)
        case lunge(remaining: Float)
        case recover(remaining: Float)
        case block
        case stunned(remaining: Float)
    }

    /// Position on the platform (x, z).
    var position: SIMD2<Float>
    var facing: Float = 0
    /// Walking velocity from input or the computer.
    var walk: SIMD2<Float> = .zero
    /// Push from hits; slowly fades.
    var knockback: SIMD2<Float> = .zero
    var action: Action = .ready
    var height: Float = 0
    var verticalVelocity: Float = 0
    var isFalling = false
    var stepPhase: Float = 0

    var forward: SIMD2<Float> { SIMD2(sin(facing), cos(facing)) }

    var canAct: Bool {
        switch action {
        case .ready, .block: !isFalling
        default: false
        }
    }
}

@Observable
final class FencingGame {
    enum Phase: Equatable {
        case loading
        case enGarde
        case fighting
        case won
        case lost
    }

    struct Banner: Equatable {
        let id = UUID()
        let text: String
        let isGood: Bool
    }

    static let winReward = 100
    static let platformRadius: Float = 5.5

    let withHelp: Bool

    private(set) var phase: Phase = .loading
    private(set) var banner: Banner?
    /// Shown with the help option when the computer is about to attack.
    private(set) var blockHint = false
    private(set) var nearEdge = false

    /// Set by the arrow buttons: x = sideways (right positive), y = towards the opponent.
    @ObservationIgnored var moveInput: SIMD2<Float> = .zero
    @ObservationIgnored var isBlockHeld = false
    @ObservationIgnored var onWin: (() -> Void)?

    @ObservationIgnored private var player = Fencer(position: [0, -2])
    @ObservationIgnored private var opponent = Fencer(position: [0, 2])
    @ObservationIgnored private var playerRig: FencerRig?
    @ObservationIgnored private var opponentRig: FencerRig?
    @ObservationIgnored private let camera = Entity()
    @ObservationIgnored private let sun = DirectionalLight()
    @ObservationIgnored private var subscription: EventSubscription?

    @ObservationIgnored private var phaseTime: Float = 0
    @ObservationIgnored private var bannerTime: Float = 0
    @ObservationIgnored private var elapsed: Float = 0
    @ObservationIgnored private var random = SeededRandom(seed: UInt64(Date().timeIntervalSince1970))
    // Computer opponent.
    @ObservationIgnored private var aiAttackCooldown: Float = 1.5
    @ObservationIgnored private var aiBlockTime: Float = 0
    @ObservationIgnored private var aiReactionDelay: Float = -1
    @ObservationIgnored private var aiStrafe: Float = 1
    /// Set after the computer parried; it strikes back right away.
    @ObservationIgnored private var aiRiposte = false
    @ObservationIgnored private var aiStrafeTime: Float = 0
    // Camera.
    @ObservationIgnored private var cameraPosition: SIMD3<Float> = .zero
    @ObservationIgnored private var cameraTarget: SIMD3<Float> = .zero

    init(withHelp: Bool) {
        self.withHelp = withHelp
    }

    // MARK: - Setup

    func buildScene(in content: RealityViewCameraContent) async {
        content.add(await FencingArena.build())

        let playerRig = FencerFactory.build(accent: FencerFactory.playerColor)
        let opponentRig = FencerFactory.build(accent: FencerFactory.opponentColor)
        content.add(playerRig.root)
        content.add(opponentRig.root)
        self.playerRig = playerRig
        self.opponentRig = opponentRig

        camera.components.set(PerspectiveCameraComponent(near: 0.1, far: 3000, fieldOfViewInDegrees: 55))
        content.add(camera)

        sun.light.intensity = 3200
        sun.light.color = UIColor(red: 1, green: 0.95, blue: 0.85, alpha: 1)
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 30, depthBias: 1)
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
        player = Fencer(position: [0, -2])
        opponent = Fencer(position: [0, 2])
        moveInput = .zero
        isBlockHeld = false
        aiAttackCooldown = 1.5
        aiBlockTime = 0
        aiReactionDelay = -1
        aiRiposte = false
        banner = nil
        blockHint = false
        nearEdge = false
        phaseTime = 0
        phase = .enGarde
        updateFacing()
        cameraTarget = desiredCameraTarget()
        cameraPosition = desiredCameraPosition()
        updateVisuals(dt: 0)
    }

    // MARK: - Player actions

    func attack() {
        guard phase == .fighting, player.canAct else { return }
        player.action = .windUp(remaining: 0.12)
    }

    // MARK: - Frame update

    private func update(dt rawDt: Float) {
        let dt = min(rawDt, 1 / 20)
        elapsed += dt
        phaseTime += dt

        switch phase {
        case .loading:
            return
        case .enGarde:
            if phaseTime > 2 {
                phase = .fighting
                show("Allez!", good: true)
            }
        case .fighting, .won, .lost:
            break
        }

        if phase == .fighting {
            controlPlayer()
            controlOpponent(dt: dt)
        } else {
            player.walk = .zero
            opponent.walk = .zero
        }

        updateFacing()
        if let hit = advance(&player, dt: dt) { resolveAttack(from: .player, distance: hit) }
        if let hit = advance(&opponent, dt: dt) { resolveAttack(from: .opponent, distance: hit) }
        keepApart()
        checkFalls(dt: dt)

        let edge = phase == .fighting && length(player.position) > Self.platformRadius - 1.2
        if edge != nearEdge { nearEdge = edge }

        if banner != nil {
            bannerTime -= dt
            if bannerTime <= 0 { banner = nil }
        }
        updateVisuals(dt: dt)
    }

    private func updateFacing() {
        let toOpponent = opponent.position - player.position
        if length(toOpponent) > 0.01 {
            player.facing = atan2(toOpponent.x, toOpponent.y)
            opponent.facing = atan2(-toOpponent.x, -toOpponent.y)
        }
    }

    private func controlPlayer() {
        if isBlockHeld, player.canAct {
            player.action = .block
        } else if player.action == .block {
            player.action = .ready
        }

        // Arrow input relative to the opponent: up = towards, right = around to the right.
        let forward = player.forward
        let right = SIMD2<Float>(-forward.y, forward.x)
        var walk = (forward * moveInput.y + right * moveInput.x)
        if length(walk) > 1 { walk = normalize(walk) }
        walk *= player.action == .block ? 1.0 : 2.6

        // Help: never walk off the edge by yourself.
        if withHelp {
            let r = length(player.position)
            if r > Self.platformRadius - 1.0 {
                let outward = normalize(player.position)
                let out = dot(walk, outward)
                if out > 0 { walk -= outward * out }
                walk -= outward * 1.2 * (r - (Self.platformRadius - 1.0))
            }
        }
        player.walk = walk
    }

    private func controlOpponent(dt: Float) {
        // React to the player's attack: sometimes block in time.
        if case .windUp = player.action, aiReactionDelay < 0, opponent.canAct {
            aiReactionDelay = random.float(0...1) < 0.55 ? 0.1 : -2
        }
        if aiReactionDelay > 0 {
            aiReactionDelay -= dt
            if aiReactionDelay <= 0 {
                aiBlockTime = 0.6
            }
        } else if aiReactionDelay < -1.5, !isWindingUp(player) {
            aiReactionDelay = -1
        }
        if aiBlockTime > 0, opponent.canAct {
            aiBlockTime -= dt
            opponent.action = aiBlockTime > 0 ? .block : .ready
            if aiBlockTime <= 0 { aiReactionDelay = -1 }
        }

        // Try to stand between the player and the centre, so hits push the player outwards.
        let toCenter = length(player.position) > 0.1 ? -normalize(player.position) : SIMD2<Float>(0, 1)
        var target = player.position + toCenter * 1.6
        if length(opponent.position) > Self.platformRadius - 1.3 {
            target = opponent.position * 0.5
        }
        aiStrafeTime -= dt
        if aiStrafeTime <= 0 {
            aiStrafe = Bool.random(using: &random) ? 1 : -1
            aiStrafeTime = random.float(1...2.5)
        }
        var walk = target - opponent.position
        if length(walk) > 1 { walk = normalize(walk) }
        let side = SIMD2<Float>(opponent.forward.y, -opponent.forward.x)
        walk += side * aiStrafe * 0.35
        opponent.walk = walk * (opponent.action == .block ? 0.8 : 2.2)

        // Counter-attack right after a successful parry, while the player stumbles.
        if aiRiposte, opponent.canAct {
            aiRiposte = false
            aiBlockTime = 0
            opponent.action = .windUp(remaining: 0.25)
            aiAttackCooldown = random.float(1.2...2.4)
        }

        // Attack when close enough, with a visible wind-up.
        aiAttackCooldown -= dt
        let distanceToPlayer = distance(opponent.position, player.position)
        if aiAttackCooldown <= 0, distanceToPlayer < 2.1, opponent.canAct, aiBlockTime <= 0 {
            opponent.action = .windUp(remaining: 0.5)
            aiAttackCooldown = random.float(1.2...2.4)
        }

        let hint = withHelp && isWindingUp(opponent)
        if hint != blockHint { blockHint = hint }
    }

    private func isWindingUp(_ fencer: Fencer) -> Bool {
        if case .windUp = fencer.action { return true }
        return false
    }

    /// Moves a fencer and runs its attack timeline. Returns a value when the lunge strikes.
    private func advance(_ fencer: inout Fencer, dt: Float) -> Float? {
        var strike: Float?
        switch fencer.action {
        case .windUp(let remaining):
            if remaining - dt <= 0 {
                fencer.action = .lunge(remaining: 0.22)
                strike = 1
            } else {
                fencer.action = .windUp(remaining: remaining - dt)
            }
        case .lunge(let remaining):
            fencer.action = remaining - dt <= 0 ? .recover(remaining: 0.35) : .lunge(remaining: remaining - dt)
        case .recover(let remaining), .stunned(let remaining):
            if remaining - dt <= 0 {
                fencer.action = .ready
            } else if case .stunned = fencer.action {
                fencer.action = .stunned(remaining: remaining - dt)
            } else {
                fencer.action = .recover(remaining: remaining - dt)
            }
        case .ready, .block:
            break
        }

        var walk = fencer.walk
        if case .lunge = fencer.action { walk = fencer.forward * 3.5 }
        if case .stunned = fencer.action { walk = .zero }
        if fencer.isFalling { walk = .zero }
        fencer.position += (walk + fencer.knockback) * dt
        fencer.knockback *= exp(-2.6 * dt)
        fencer.stepPhase += length(walk) * dt * 4
        return strike
    }

    private enum Side { case player, opponent }

    private func resolveAttack(from side: Side, distance _: Float) {
        let attacker = side == .player ? player : opponent
        var defender = side == .player ? opponent : player
        let offset = defender.position - attacker.position
        let distance = length(offset)
        // The lunge reaches about 2.3 m and must point roughly at the other fencer.
        guard distance < 2.3, distance > 0.01, dot(normalize(offset), attacker.forward) > 0.6 else { return }
        let direction = normalize(offset)

        var attackerAfter = attacker
        if defender.action == .block {
            // Parried: both are pushed apart a little, the attacker stumbles.
            defender.knockback += direction * 1.5
            attackerAfter.knockback -= direction * 2.5
            attackerAfter.action = .stunned(remaining: 0.45)
            show(side == .player ? "Geblockt!" : "Super geblockt!", good: side == .opponent)
            if side == .player { aiRiposte = true }
        } else {
            defender.knockback += direction * 7.5
            defender.action = .stunned(remaining: 0.5)
            show(side == .player ? "Treffer!" : "Getroffen!", good: side == .player)
        }

        if side == .player {
            player = attackerAfter
            opponent = defender
            if opponent.action != .block { aiBlockTime = 0 }
        } else {
            opponent = attackerAfter
            player = defender
        }
    }

    /// Fencers can't walk through each other.
    private func keepApart() {
        let offset = opponent.position - player.position
        let distance = length(offset)
        let minimum: Float = 0.9
        guard distance < minimum, distance > 0.001 else { return }
        let push = normalize(offset) * (minimum - distance) / 2
        player.position -= push
        opponent.position += push
    }

    private func checkFalls(dt: Float) {
        for isPlayer in [true, false] {
            var fencer = isPlayer ? player : opponent
            if !fencer.isFalling, length(fencer.position) > Self.platformRadius {
                fencer.isFalling = true
                fencer.knockback = normalize(fencer.position) * 2
            }
            if fencer.isFalling {
                fencer.verticalVelocity -= 18 * dt
                fencer.height += fencer.verticalVelocity * dt
                if phase == .fighting {
                    phase = isPlayer ? .lost : .won
                    phaseTime = 0
                    blockHint = false
                    nearEdge = false
                    show(isPlayer ? "Runtergefallen!" : "Gewonnen!", good: !isPlayer)
                    if !isPlayer { onWin?() }
                }
            }
            if isPlayer { player = fencer } else { opponent = fencer }
        }
    }

    private func show(_ text: String, good: Bool) {
        banner = Banner(text: text, isGood: good)
        bannerTime = 1.3
    }

    // MARK: - Visuals

    private func updateVisuals(dt: Float) {
        if let playerRig { pose(playerRig, player) }
        if let opponentRig { pose(opponentRig, opponent) }

        // Camera behind the player, looking past them at the opponent.
        let desiredPosition = desiredCameraPosition()
        let desiredTarget = desiredCameraTarget()
        if dt > 0 {
            let blend = SIMD3<Float>(repeating: 1 - exp(-5 * dt))
            cameraPosition = simd_mix(cameraPosition, desiredPosition, blend)
            cameraTarget = simd_mix(cameraTarget, desiredTarget, blend)
        }
        camera.look(at: cameraTarget, from: cameraPosition, relativeTo: nil)
    }

    private func desiredCameraPosition() -> SIMD3<Float> {
        let p = SIMD3<Float>(player.position.x, max(player.height, -4), player.position.y)
        let back = -SIMD3<Float>(player.forward.x, 0, player.forward.y)
        // Over the right (sword) shoulder, so the player doesn't hide the opponent.
        let right = SIMD3<Float>(-player.forward.y, 0, player.forward.x)
        return p + back * 4.4 + right * 1.9 + [0, 2.8, 0]
    }

    private func desiredCameraTarget() -> SIMD3<Float> {
        let middle = (player.position + opponent.position) / 2
        return SIMD3(middle.x, 1.1, middle.y)
    }

    private func pose(_ rig: FencerRig, _ fencer: Fencer) {
        rig.root.position = [fencer.position.x, fencer.height, fencer.position.y]
        rig.root.orientation = simd_quatf(angle: fencer.facing, axis: [0, 1, 0])

        // Arm angle: -π/2 points straight forward, more negative raises the sword.
        var armAngle: Float = -1.15
        var swordPitch: Float = 0
        var lungeOffset: Float = 0
        var lean: Float = 0
        switch fencer.action {
        case .ready:
            break
        case .windUp:
            armAngle = -2.5
            lean = -0.12
        case .lunge:
            armAngle = -1.57
            lungeOffset = 0.45
            lean = 0.25
        case .recover:
            armAngle = -1.4
            lungeOffset = 0.2
        case .block:
            armAngle = -1.35
            swordPitch = -1.57
        case .stunned:
            armAngle = -0.6
            lean = -0.3
        }
        if fencer.isFalling {
            armAngle = -2.8
            lean = sin(elapsed * 8) * 0.5
        }
        rig.swordArm.orientation = simd_quatf(angle: armAngle, axis: [1, 0, 0])
        rig.sword.orientation = simd_quatf(angle: swordPitch, axis: [1, 0, 0]) * simd_quatf(angle: swordPitch != 0 ? 0.4 : 0, axis: [0, 0, 1])
        rig.body.position = [0, 0, lungeOffset]
        rig.body.orientation = simd_quatf(angle: lean, axis: [1, 0, 0])

        let swing = sin(fencer.stepPhase) * 0.5
        for (index, leg) in rig.legs.enumerated() {
            leg.orientation = simd_quatf(angle: index == 0 ? swing : -swing, axis: [1, 0, 0])
        }
    }
}

// MARK: - Arena

/// A round stone platform on a rock pillar above a lake, surrounded by mountains.
enum FencingArena {
    static func build() async -> Entity {
        let root = Entity()
        let radius = FencingGame.platformRadius

        // Platform with a red danger ring at the edge and an emblem in the middle.
        var top = MeshBuilder()
        var ring = MeshBuilder()
        var emblem = MeshBuilder()
        let segments = 64
        for i in 0..<segments {
            let a0 = Float(i) / Float(segments) * 2 * .pi
            let a1 = Float(i + 1) / Float(segments) * 2 * .pi
            let d0 = SIMD3<Float>(cos(a0), 0, sin(a0))
            let d1 = SIMD3<Float>(cos(a1), 0, sin(a1))
            let up = SIMD3<Float>(0, 1, 0)
            top.addQuad(d0 * 1.4, d1 * 1.4, d1 * (radius - 0.6), d0 * (radius - 0.6), normal: up)
            ring.addQuad(d0 * (radius - 0.6) + [0, 0.005, 0], d1 * (radius - 0.6) + [0, 0.005, 0],
                         d1 * radius + [0, 0.005, 0], d0 * radius + [0, 0.005, 0], normal: up)
            emblem.addQuad(d0 * 0.001, d1 * 0.001, d1 * 1.4, d0 * 1.4, normal: up)
        }
        if let entity = top.makeEntity(material: TrackFactory.colorMaterial([0.78, 0.74, 0.68], roughness: 0.6)) {
            root.addChild(entity)
        }
        if let entity = ring.makeEntity(material: RingVisual.glowing(UIColor(red: 0.9, green: 0.15, blue: 0.1, alpha: 1), intensity: 0.4)) {
            root.addChild(entity)
        }
        if let entity = emblem.makeEntity(material: TrackFactory.colorMaterial([0.95, 0.75, 0.2], roughness: 0.3, metallic: 0.8)) {
            root.addChild(entity)
        }
        let slab = ModelEntity(mesh: .generateCylinder(height: 0.6, radius: radius), materials: [TrackFactory.colorMaterial([0.55, 0.52, 0.48], roughness: 0.8)])
        slab.position = [0, -0.302, 0]
        root.addChild(slab)

        // Rock pillar and lake far below.
        let pillar = ModelEntity(mesh: .generateCylinder(height: 40, radius: radius * 0.6),
                                 materials: [TrackFactory.colorMaterial([0.42, 0.33, 0.25], roughness: 1)])
        pillar.position = [0, -20.5, 0]
        root.addChild(pillar)
        var water = MeshBuilder()
        water.addQuad([-800, -40, -800], [800, -40, -800], [800, -40, 800], [-800, -40, 800], normal: [0, 1, 0])
        if let lake = water.makeEntity(material: TrackFactory.colorMaterial([0.12, 0.35, 0.55], roughness: 0.15, metallic: 0.3)) {
            root.addChild(lake)
        }

        // Mountains all around.
        var rng = SeededRandom(seed: 99)
        var mountains = MeshBuilder()
        var caps = MeshBuilder()
        for i in 0..<26 {
            let angle = Float(i) / 26 * 2 * .pi + rng.float(-0.1...0.1)
            let distanceAway = rng.float(220...380)
            let height = rng.float(90...200)
            let base = SIMD3<Float>(cos(angle) * distanceAway, -42, sin(angle) * distanceAway)
            let width = height * rng.float(0.7...1.0)
            mountains.addCone(base: base, radius: width, height: height, segments: 9)
            caps.addCone(base: base + [0, height * 0.7, 0], radius: width * 0.3, height: height * 0.3, segments: 9)
        }
        if let entity = mountains.makeEntity(material: TrackFactory.colorMaterial([0.3, 0.36, 0.3], roughness: 1)) {
            root.addChild(entity)
        }
        if let entity = caps.makeEntity(material: TrackFactory.colorMaterial([0.95, 0.96, 1], roughness: 0.6)) {
            root.addChild(entity)
        }
        return root
    }
}
