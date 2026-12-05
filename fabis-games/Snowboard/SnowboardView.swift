//
//  SnowboardView.swift
//  fabis-games
//

import RealityKit
import SwiftUI

/// How the snowboarder is steered.
enum SnowboardSteering: String, CaseIterable, Identifiable {
    case buttons
    case tilt

    static let storageKey = "snowboardSteering"

    var id: String { rawValue }
    var title: String { self == .buttons ? "Pfeile" : "Neigen" }
    var systemImage: String { self == .buttons ? "arrow.left.arrow.right" : "iphone.landscape" }
}

struct SnowboardView: View {
    let onExit: () -> Void
    @State private var game: SnowboardGame
    @State private var tilt = TiltSteering()
    @AppStorage(SnowboardSteering.storageKey) private var steeringMode: SnowboardSteering = .buttons

    init(progress: PlayerProgress, onExit: @escaping () -> Void) {
        self.onExit = onExit
        let game = SnowboardGame(hasRocket: progress.isUnlocked(item: SnowboardGame.rocketItemID, price: SnowboardGame.rocketPrice))
        game.onCoins = { progress.addCoins($0) }
        _game = State(initialValue: game)
    }

    var body: some View {
        ZStack {
            RealityView { content in
                content.camera = .virtual
                if let environment = try? await ProceduralTextures.environment(for: .snow) {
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
                        Text("Die Piste wird präpariert …")
                            .font(.title3.bold())
                            .foregroundStyle(.white)
                    }
                }
            } else {
                SnowboardHUD(game: game, steeringMode: steeringMode, onExit: onExit)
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

private struct SnowboardHUD: View {
    let game: SnowboardGame
    let steeringMode: SnowboardSteering
    let onExit: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        let scale: CGFloat = isCompact ? 0.8 : 1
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
                        stat("RAMPEN", "\(game.rampsJumped)/\(game.rampsTotal)")
                        stat("ZEIT", RaceGame.format(game.displayTime))
                        stat("TEMPO", "\(game.speedKmh) km/h")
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
                }
                Spacer()
                HStack(alignment: .bottom) {
                    switch steeringMode {
                    case .buttons:
                        SnowboardArrows(game: game, scale: scale)
                    case .tilt:
                        TiltHint()
                    }
                    Spacer()
                    if game.hasRocket {
                        RocketButton(game: game, scale: scale)
                    }
                    Button {
                        game.hop()
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 40 * scale, weight: .heavy))
                            Text("SPRUNG")
                                .font(.system(size: 15 * scale, weight: .black, design: .rounded))
                        }
                        .foregroundStyle(.white)
                        .frame(width: 120 * scale, height: 120 * scale)
                        .background(Color.cyan.opacity(0.7), in: .circle)
                        .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Springen")
                }
            }
            .padding(.horizontal, isCompact ? 16 : 28)
            .padding(.vertical, isCompact ? 10 : 20)

            VStack {
                if let banner = game.banner {
                    Text(banner.text)
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(Color.green.opacity(0.85), in: .capsule)
                        .id(banner.id)
                        .transition(.scale.combined(with: .opacity))
                }
                Spacer()
            }
            .padding(.top, 80)
            .animation(.spring(duration: 0.3), value: game.banner)
            .allowsHitTesting(false)

            if case .countdown(let value) = game.phase {
                Text("\(value)")
                    .font(.system(size: 120, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 10)
                    .allowsHitTesting(false)
            } else if game.phase == .riding && game.displayTime < 1 {
                Text("LOS!")
                    .font(.system(size: 120, weight: .black, design: .rounded))
                    .foregroundStyle(.green)
                    .shadow(color: .black.opacity(0.6), radius: 10)
                    .allowsHitTesting(false)
            }

            if game.phase == .finished {
                SnowboardResultView(game: game, onExit: onExit)
                    .scaleEffect(isCompact ? 0.85 : 1)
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

/// Fires the rocket backpack; the ring shows how far it has recharged.
private struct RocketButton: View {
    let game: SnowboardGame
    var scale: CGFloat = 1

    var body: some View {
        let ready = game.rocketCharge >= 1 && !game.isRocketBurning
        Button {
            game.fireRocket()
        } label: {
            ZStack {
                Circle().fill(game.isRocketBurning ? Color.orange : Color.red.opacity(ready ? 0.85 : 0.4))
                Circle()
                    .trim(from: 0, to: CGFloat(game.isRocketBurning ? 1 : game.rocketCharge))
                    .stroke(.white, style: StrokeStyle(lineWidth: 5 * scale, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(4 * scale)
                VStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 34 * scale, weight: .heavy))
                    Text("RAKETE")
                        .font(.system(size: 14 * scale, weight: .black, design: .rounded))
                }
                .foregroundStyle(.white)
            }
            .frame(width: 110 * scale, height: 110 * scale)
            .scaleEffect(game.isRocketBurning ? 1.08 : 1)
            .animation(.spring(duration: 0.3), value: game.isRocketBurning)
        }
        .buttonStyle(.plain)
        .disabled(!ready || game.phase != .riding)
        .accessibilityLabel("Rakete")
        .accessibilityValue(ready ? "Bereit" : "Lädt")
        .padding(.trailing, 12 * scale)
    }
}

private struct SnowboardArrows: View {
    let game: SnowboardGame
    var scale: CGFloat = 1
    @State private var left = false
    @State private var right = false

    var body: some View {
        HStack(spacing: 18 * scale) {
            arrow("chevron.left", label: "Links") { left = $0; update() }
            arrow("chevron.right", label: "Rechts") { right = $0; update() }
        }
    }

    private func update() {
        game.steering = (right ? 1 : 0) - (left ? 1 : 0)
    }

    private func arrow(_ symbol: String, label: String, onChange: @escaping (Bool) -> Void) -> some View {
        HoldButton(onChange: onChange) { pressed in
            Image(systemName: symbol)
                .font(.system(size: 44 * scale, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 110 * scale, height: 110 * scale)
                .background(.black.opacity(pressed ? 0.6 : 0.35), in: .circle)
                .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 3))
        }
        .accessibilityLabel(label)
    }
}

private struct SnowboardResultView: View {
    let game: SnowboardGame
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "figure.snowboarding")
                .font(.system(size: 48))
            Text("Im Ziel!")
                .font(.system(size: 44, weight: .black, design: .rounded))
            CoinLabel(amount: game.coinsEarned, prefix: "+")
                .font(.title.bold())
            VStack(spacing: 4) {
                HStack { Text("Rampen"); Spacer(); Text("\(game.rampsJumped) von \(game.rampsTotal)").bold() }
                HStack { Text("Zeit"); Spacer(); Text(RaceGame.format(game.displayTime)).bold().monospacedDigit() }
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
