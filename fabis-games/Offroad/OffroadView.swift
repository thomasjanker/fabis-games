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

    init(progress: PlayerProgress, onExit: @escaping () -> Void) {
        self.onExit = onExit
        let game = OffroadGame()
        game.onCoins = { progress.addCoins($0) }
        _game = State(initialValue: game)
    }

    var body: some View {
        ZStack {
            RealityView { content in
                content.camera = .virtual
                if let environment = try? await ProceduralTextures.environment(for: .forest) {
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
                        Text("Die Berge werden aufgebaut …")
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
                        stat("GIPFEL", "\(game.summitsReached.count)/\(game.summitsTotal)")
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
                        Speedometer(speed: game.speedKmh, maxSpeed: 120)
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
                        Speedometer(speed: game.speedKmh, maxSpeed: 120)
                            .frame(width: 160, height: 160)
                    }
                    PedalControls(game: game, scale: controlScale)
                }
            }
            .padding(.horizontal, isCompact ? 16 : 28)
            .padding(.vertical, isCompact ? 10 : 20)

            VStack(spacing: 12) {
                if game.slideWarning > 0 && game.phase == .driving {
                    SlideWarning(level: game.slideWarning)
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
        .accessibilityLabel("Nächster Gipfel: \(game.targetName), \(game.targetDistance) Meter")
    }
}

/// Red warning with a bar that fills up while the car slides on steep rock.
private struct SlideWarning: View {
    let level: Float

    var body: some View {
        VStack(spacing: 6) {
            Label("Zu steil – du rutschst!", systemImage: "exclamationmark.triangle.fill")
                .font(.headline.bold())
            Capsule()
                .fill(.white.opacity(0.3))
                .frame(width: 220, height: 10)
                .overlay(alignment: .leading) {
                    Capsule().fill(.yellow).frame(width: 220 * CGFloat(min(level, 1)), height: 10)
                }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Color.red.opacity(0.8), in: .rect(cornerRadius: 16))
    }
}

private struct OffroadResultView: View {
    let game: OffroadGame
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "mountain.2.fill")
                .font(.system(size: 44))
            Text("Alle Gipfel geschafft!")
                .font(.system(size: 38, weight: .black, design: .rounded))
            CoinLabel(amount: game.coinsEarned, prefix: "+")
                .font(.title.bold())
            VStack(spacing: 4) {
                HStack { Text("Zeit"); Spacer(); Text(RaceGame.format(game.displayTime)).bold().monospacedDigit() }
                HStack { Text("Explosionen"); Spacer(); Text("\(game.explosions)").bold() }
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
