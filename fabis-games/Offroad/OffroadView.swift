//
//  OffroadView.swift
//  fabis-games
//

import RealityKit
import SwiftUI

/// Off-road driving through the mountains with HUD and touch controls.
struct OffroadView: View {
    let onExit: () -> Void
    @State private var game: OffroadGame
    @State private var tilt = TiltSteering()
    @AppStorage(SteeringMode.storageKey) private var steeringMode: SteeringMode = .buttons

    init(car: CarSpec, land: OffroadLand, progress: PlayerProgress, onExit: @escaping () -> Void) {
        self.onExit = onExit
        let game = OffroadGame(car: car, land: land,
                               hasParachute: progress.isUnlocked(.parachute), hasJet: progress.isUnlocked(.jet))
        game.onCoins = { progress.addCoins($0) }
        _game = State(initialValue: game)
    }

    var body: some View {
        ZStack {
            RealityView { content in
                content.camera = .virtual
                if let environment = try? await ProceduralTextures.environment(for: game.land == .canyon ? .desert : .forest) {
                    content.environment = .skybox(environment)
                }
                await game.buildScene(in: content)
            }
            .ignoresSafeArea()

            if game.phase == .loading {
                ZStack {
                    Color.black.ignoresSafeArea()
                    VStack(spacing: 16) {
                        ProgressView().controlSize(.large).tint(.white)
                        Text("\(game.land.name) wird aufgebaut …")
                            .font(.title3.bold())
                            .foregroundStyle(.white)
                    }
                }
            } else {
                OffroadHUD(game: game, steeringMode: steeringMode, onExit: onExit)
            }
        }
        .background(.black)
        .onAppear {
            if steeringMode == .tilt {
                tilt.start()
                game.steeringProvider = { [tilt] in tilt.steering }
            }
        }
        .onDisappear {
            game.stop()
            tilt.stop()
        }
    }
}

private struct OffroadHUD: View {
    let game: OffroadGame
    let steeringMode: SteeringMode
    let onExit: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }
    private var controlScale: CGFloat { isCompact ? 0.78 : 1 }

    var body: some View {
        ZStack {
            VStack {
                HStack(alignment: .top, spacing: 12) {
                    Button(action: onExit) {
                        Image(systemName: "xmark")
                            .font(.title3.bold())
                            .frame(width: 48, height: 48)
                            .background(.ultraThinMaterial, in: .circle)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)
                    .accessibilityLabel("Zurück zum Menü")

                    HStack(spacing: 18) {
                        stat(game.land.goalTitle, "\(game.goalsReached.count)/\(game.goalsTotal)")
                        stat("HÖHE", "\(game.altitude) m")
                        if !isCompact {
                            stat("ZEIT", RaceGame.format(game.displayTime))
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text("MÜNZEN").font(.caption2.bold()).foregroundStyle(.white.opacity(0.7))
                            CoinLabel(amount: game.coinsEarned).font(.title2.bold())
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.45), in: .rect(cornerRadius: 14))

                    Spacer()
                    if !game.targetName.isEmpty {
                        TargetCompass(game: game)
                    }
                    if isCompact {
                        Speedometer(speed: game.speedKmh, maxSpeed: 160)
                            .frame(width: 100, height: 100)
                    }
                }
                Spacer()
                HStack(alignment: .bottom, spacing: 16) {
                    switch steeringMode {
                    case .buttons:
                        SteeringControls(game: game, scale: controlScale)
                    case .wheel:
                        SteeringWheelControl(game: game, size: 190 * controlScale)
                    case .tilt:
                        TiltHint()
                    }
                    Spacer()
                    if !isCompact {
                        Speedometer(speed: game.speedKmh, maxSpeed: 160)
                            .frame(width: 160, height: 160)
                    }
                    if game.hasJet {
                        JetButton(game: game, scale: controlScale)
                    }
                    if game.hasParachute {
                        ParachuteButton(game: game, scale: controlScale)
                    }
                    PedalControls(game: game, scale: controlScale)
                }
            }
            .padding(.horizontal, isCompact ? 16 : 28)
            .padding(.vertical, isCompact ? 10 : 20)

            VStack(spacing: 12) {
                if game.isNearEdge && game.phase == .driving {
                    Label("Vorsicht, Abgrund!", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Color.orange.opacity(0.9), in: .capsule)
                }
                if let banner = game.banner {
                    Text(banner.text)
                        .font(.system(size: banner.isGood ? 30 : 40, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(banner.isGood ? Color.green.opacity(0.85) : Color.red.opacity(0.85), in: .capsule)
                        .id(banner.id)
                        .transition(.scale.combined(with: .opacity))
                }
                Spacer()
            }
            .padding(.top, isCompact ? 70 : 100)
            .animation(.spring(duration: 0.3), value: game.banner)
            .animation(.easeOut(duration: 0.2), value: game.isNearEdge)
            .allowsHitTesting(false)

            if game.phase == .finished {
                OffroadResultView(game: game, onExit: onExit)
                    .scaleEffect(isCompact ? 0.8 : 1)
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption2.bold()).foregroundStyle(.white.opacity(0.7))
            Text(value).font(.title2.bold()).monospacedDigit()
        }
    }
}

/// Hold to fire the jet; the ring shows how much fuel is left.
private struct JetButton: View {
    let game: OffroadGame
    var scale: CGFloat = 1

    var body: some View {
        HoldButton(onChange: { game.jetHeld = $0 }) { _ in
            ZStack {
                Circle().fill(game.isJetBurning ? Color.orange : Color.red.opacity(game.jetFuel > 0.05 ? 0.8 : 0.35))
                Circle()
                    .trim(from: 0, to: CGFloat(game.jetFuel))
                    .stroke(.white, style: StrokeStyle(lineWidth: 5 * scale, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(4 * scale)
                VStack(spacing: 2) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 30 * scale, weight: .heavy))
                    Text("DÜSE")
                        .font(.system(size: 13 * scale, weight: .black, design: .rounded))
                }
                .foregroundStyle(.white)
            }
            .frame(width: 100 * scale, height: 100 * scale)
        }
        .accessibilityLabel("Düsenantrieb")
        .accessibilityValue("\(Int(game.jetFuel * 100)) Prozent")
    }
}

/// Opens the parachute; lights up and pulses while the car is falling.
private struct ParachuteButton: View {
    let game: OffroadGame
    var scale: CGFloat = 1
    @State private var pulse = false

    var body: some View {
        let ready = game.canOpenParachute
        Button(action: game.openParachute) {
            VStack(spacing: 4) {
                Image(systemName: "umbrella.fill")
                    .font(.system(size: 32 * scale, weight: .heavy))
                Text("FALLSCHIRM")
                    .font(.system(size: 11 * scale, weight: .black, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(width: 100 * scale, height: 100 * scale)
            .background(ready ? Color.red.opacity(0.9) : (game.isParachuteOpen ? Color.green.opacity(0.7) : Color.black.opacity(0.35)), in: .circle)
            .overlay(Circle().strokeBorder(.white.opacity(ready ? 1 : 0.5), lineWidth: ready ? 4 : 3))
            .scaleEffect(ready && pulse ? 1.12 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!ready)
        .accessibilityLabel("Fallschirm öffnen")
        .onChange(of: ready) { _, isReady in
            if isReady {
                withAnimation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true)) { pulse = true }
            } else {
                withAnimation(.easeOut(duration: 0.15)) { pulse = false }
            }
        }
    }
}

/// Arrow pointing to the nearest summit that hasn't been reached yet.
private struct TargetCompass: View {
    let game: OffroadGame

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "location.north.fill")
                .font(.title2.bold())
                .foregroundStyle(.orange)
                .rotationEffect(.radians(game.targetAngle))
                .animation(.easeOut(duration: 0.2), value: game.targetAngle)
            VStack(alignment: .leading, spacing: 0) {
                Text(game.targetName).font(.subheadline.bold())
                Text("\(game.targetDistance) m").font(.caption.bold()).foregroundStyle(.white.opacity(0.75))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.black.opacity(0.45), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Nächstes Ziel: \(game.targetName), \(game.targetDistance) Meter")
    }
}

private struct OffroadResultView: View {
    let game: OffroadGame
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: game.land.systemImage)
                .font(.system(size: 44))
            Text("Alles geschafft!")
                .font(.system(size: 38, weight: .black, design: .rounded))
            CoinLabel(amount: game.coinsEarned, prefix: "+")
                .font(.title.bold())
            VStack(spacing: 4) {
                HStack { Text("Zeit"); Spacer(); Text(RaceGame.format(game.displayTime)).bold().monospacedDigit() }
                HStack { Text("Unfälle"); Spacer(); Text("\(game.crashes)").bold() }
            }
            .font(.title3)
            .frame(width: 260)
            HStack(spacing: 14) {
                Button(action: game.restart) {
                    Label("Nochmal", systemImage: "arrow.counterclockwise")
                        .frame(minWidth: 130)
                        .padding(.vertical, 12)
                        .background(.orange, in: .rect(cornerRadius: 14))
                }
                Button(action: onExit) {
                    Label("Menü", systemImage: "house.fill")
                        .frame(minWidth: 130)
                        .padding(.vertical, 12)
                        .background(.white.opacity(0.2), in: .rect(cornerRadius: 14))
                }
            }
            .buttonStyle(.plain)
            .font(.headline)
        }
        .foregroundStyle(.white)
        .padding(28)
        .background(.black.opacity(0.7), in: .rect(cornerRadius: 28))
    }
}
