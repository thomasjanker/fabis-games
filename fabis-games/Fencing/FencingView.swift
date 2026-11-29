//
//  FencingView.swift
//  fabis-games
//

import RealityKit
import SwiftUI

/// The 3D duel with arrow buttons, attack and block on top.
struct FencingView: View {
    let onExit: () -> Void
    @State private var game: FencingGame

    init(withHelp: Bool, progress: PlayerProgress, onExit: @escaping () -> Void) {
        self.onExit = onExit
        let game = FencingGame(withHelp: withHelp)
        game.onWin = { progress.addCoins(FencingGame.winReward) }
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
                    ProgressView().controlSize(.large).tint(.white)
                }
            } else {
                FencingHUD(game: game, onExit: onExit)
            }
        }
        .background(.black)
        .onDisappear { game.stop() }
    }
}

private struct FencingHUD: View {
    let game: FencingGame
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

                    HStack(spacing: 10) {
                        Label("Du", systemImage: "person.fill").foregroundStyle(Color(FencerFactory.playerColor))
                        Text("gegen").foregroundStyle(.gray)
                        Label("Computer", systemImage: "desktopcomputer").foregroundStyle(Color(FencerFactory.opponentColor))
                    }
                    .font(.headline)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.white.opacity(0.85), in: .capsule)

                    Spacer()
                    if game.nearEdge {
                        Label("Achtung, Rand!", systemImage: "exclamationmark.triangle.fill")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.orange.opacity(0.9), in: .capsule)
                    }
                }
                Spacer()
                HStack(alignment: .bottom) {
                    MoveButtons(game: game, scale: scale)
                    Spacer()
                    FightButtons(game: game, scale: scale)
                }
            }
            .padding(.horizontal, isCompact ? 16 : 28)
            .padding(.vertical, isCompact ? 10 : 20)

            VStack {
                if game.phase == .enGarde {
                    callout("En garde!", color: .white)
                } else if game.blockHint {
                    Label("Jetzt blocken!", systemImage: "shield.fill")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(Color.blue.opacity(0.85), in: .capsule)
                }
                Spacer()
            }
            .padding(.top, 80)
            .allowsHitTesting(false)

            // Feedback near the top so it doesn't cover the fencers.
            VStack {
                if let banner = game.banner, game.phase == .fighting || game.phase == .enGarde {
                    Text(banner.text)
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(banner.isGood ? Color.green.opacity(0.85) : Color.red.opacity(0.8), in: .capsule)
                        .id(banner.id)
                        .transition(.scale.combined(with: .opacity))
                }
                Spacer()
            }
            .padding(.top, game.blockHint ? 140 : 80)
            .allowsHitTesting(false)

            if game.phase == .won || game.phase == .lost {
                FencingResultView(won: game.phase == .won, onRestart: game.restart, onExit: onExit)
                    .scaleEffect(isCompact ? 0.85 : 1)
            }
        }
        .animation(.spring(duration: 0.3), value: game.banner)
    }

    private func callout(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 80, weight: .black, design: .rounded))
            .foregroundStyle(color)
            .shadow(color: .black.opacity(0.6), radius: 10)
    }
}

/// Four arrows to walk: towards/away from the opponent and around them.
private struct MoveButtons: View {
    let game: FencingGame
    var scale: CGFloat = 1

    @State private var pressed: Set<String> = []

    var body: some View {
        let size = 72 * scale
        VStack(spacing: 6) {
            arrow("chevron.up", id: "up", size: size)
            HStack(spacing: size * 0.55) {
                arrow("chevron.left", id: "left", size: size)
                arrow("chevron.right", id: "right", size: size)
            }
            arrow("chevron.down", id: "down", size: size)
        }
    }

    private func arrow(_ symbol: String, id: String, size: CGFloat) -> some View {
        HoldButton(onChange: { isDown in
            if isDown { pressed.insert(id) } else { pressed.remove(id) }
            let x: Float = (pressed.contains("right") ? 1 : 0) - (pressed.contains("left") ? 1 : 0)
            let y: Float = (pressed.contains("up") ? 1 : 0) - (pressed.contains("down") ? 1 : 0)
            game.moveInput = [x, y]
        }) { isDown in
            Image(systemName: symbol)
                .font(.system(size: size * 0.4, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(.black.opacity(isDown ? 0.6 : 0.35), in: .circle)
                .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 3))
        }
        .accessibilityLabel(label(for: id))
    }

    private func label(for id: String) -> String {
        switch id {
        case "up": "Vorwärts"
        case "down": "Rückwärts"
        case "left": "Nach links"
        default: "Nach rechts"
        }
    }
}

/// Block (hold) and attack (tap).
private struct FightButtons: View {
    let game: FencingGame
    var scale: CGFloat = 1

    var body: some View {
        HStack(alignment: .bottom, spacing: 16 * scale) {
            HoldButton(onChange: { game.isBlockHeld = $0 }) { isDown in
                bigButton("BLOCKEN", symbol: "shield.fill", color: .blue, active: isDown || game.blockHint)
            }
            .accessibilityLabel("Blocken")

            Button {
                game.attack()
            } label: {
                bigButton("ANGRIFF", symbol: "figure.fencing", color: .red, active: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Angriff")
        }
    }

    private func bigButton(_ title: String, symbol: String, color: Color, active: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 40 * scale, weight: .heavy))
            Text(title)
                .font(.system(size: 15 * scale, weight: .black, design: .rounded))
        }
        .foregroundStyle(.white)
        .frame(width: 130 * scale, height: 130 * scale)
        .background(color.opacity(active ? 0.95 : 0.6), in: .circle)
        .overlay(Circle().strokeBorder(.white.opacity(active ? 1 : 0.6), lineWidth: active ? 5 : 3))
    }
}

private struct FencingResultView: View {
    let won: Bool
    let onRestart: () -> Void
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: won ? "trophy.fill" : "figure.fall")
                .font(.system(size: 48))
                .foregroundStyle(won ? .yellow : .white)
            Text(won ? "Gewonnen!" : "Runtergefallen!")
                .font(.system(size: 44, weight: .black, design: .rounded))
            if won {
                CoinLabel(amount: FencingGame.winReward, prefix: "+")
                    .font(.title.bold())
            } else {
                Text("Kein Problem – du verlierst keine Münzen.")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.85))
            }
            HStack(spacing: 14) {
                Button(action: onRestart) {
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
