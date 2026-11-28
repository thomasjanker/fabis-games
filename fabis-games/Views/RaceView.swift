//
//  RaceView.swift
//  fabis-games
//

import RealityKit
import SwiftUI

/// The 3D race with the HUD and touch controls on top.
struct RaceView: View {
    let onExit: () -> Void
    @State private var game: RaceGame

    init(car: CarSpec, track: TrackSpec, onExit: @escaping () -> Void) {
        self.onExit = onExit
        _game = State(initialValue: RaceGame(car: car, track: track))
    }

    var body: some View {
        ZStack {
            RealityView { content in
                content.camera = .virtual
                if let environment = try? await ProceduralTextures.environment(for: game.track.theme) {
                    content.environment = .skybox(environment)
                }
                await game.buildScene(in: content)
            }
            .ignoresSafeArea()

            if game.phase == .loading {
                LoadingView(track: game.track)
            } else {
                RaceHUD(game: game, onExit: onExit)
            }
        }
        .background(.black)
        .onDisappear {
            game.stop()
        }
    }
}

private struct LoadingView: View {
    let track: TrackSpec

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 16) {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                Text("\(track.name) wird aufgebaut …")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
            }
        }
    }
}

/// Everything drawn on top of the 3D view.
private struct RaceHUD: View {
    let game: RaceGame
    let onExit: () -> Void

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

                    LapPanel(game: game)
                    Spacer()
                    OffRoadBadge(game: game)
                }
                Spacer()
                HStack(alignment: .bottom, spacing: 16) {
                    SteeringControls(game: game)
                    Spacer()
                    SpeedometerPanel(game: game)
                    PedalControls(game: game)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 20)

            CountdownOverlay(game: game)

            if game.phase == .finished {
                FinishView(game: game, onExit: onExit)
            }
        }
    }
}

// MARK: - Info panels

private struct LapPanel: View {
    let game: RaceGame

    var body: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                Text("RUNDE")
                    .font(.caption2.bold())
                    .foregroundStyle(.white.opacity(0.7))
                Text("\(min(game.lap, game.track.laps))/\(game.track.laps)")
                    .font(.title2.bold())
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("ZEIT")
                    .font(.caption2.bold())
                    .foregroundStyle(.white.opacity(0.7))
                Text(RaceGame.format(game.displayTime))
                    .font(.title2.bold())
                    .monospacedDigit()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(.black.opacity(0.45), in: .rect(cornerRadius: 14))
    }
}

private struct OffRoadBadge: View {
    let game: RaceGame

    var body: some View {
        if game.isOffRoad && game.phase == .racing {
            Label("Neben der Strecke!", systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.orange.opacity(0.85), in: .capsule)
                .transition(.opacity)
        }
    }
}

private struct SpeedometerPanel: View {
    let game: RaceGame

    var body: some View {
        Speedometer(speed: game.speedKmh)
            .frame(width: 170, height: 170)
    }
}

private struct CountdownOverlay: View {
    let game: RaceGame

    var body: some View {
        Group {
            if case .countdown(let value) = game.phase {
                countdownText("\(value)", color: .white)
            } else if game.phase == .racing && game.displayTime < 1 {
                countdownText("LOS!", color: .green)
            }
        }
        .allowsHitTesting(false)
    }

    private func countdownText(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 120, weight: .black, design: .rounded))
            .foregroundStyle(color)
            .shadow(color: .black.opacity(0.6), radius: 10)
            .contentTransition(.numericText())
            .id(text)
            .transition(.scale.combined(with: .opacity))
    }
}

private struct FinishView: View {
    let game: RaceGame
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "flag.checkered")
                .font(.system(size: 44))
            Text("Ziel!")
                .font(.system(size: 44, weight: .black, design: .rounded))

            VStack(spacing: 4) {
                ForEach(Array(game.lapTimes.enumerated()), id: \.offset) { index, time in
                    HStack {
                        Text("Runde \(index + 1)")
                        Spacer()
                        Text(RaceGame.format(time))
                            .monospacedDigit()
                            .fontWeight(time == game.bestLap ? .bold : .regular)
                            .foregroundStyle(time == game.bestLap ? .yellow : .white)
                    }
                }
                Divider().overlay(.white.opacity(0.5))
                HStack {
                    Text("Gesamt").bold()
                    Spacer()
                    Text(RaceGame.format(game.totalTime))
                        .bold()
                        .monospacedDigit()
                }
            }
            .font(.title3)
            .frame(width: 260)

            HStack(spacing: 14) {
                Button {
                    game.resetRace()
                } label: {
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
