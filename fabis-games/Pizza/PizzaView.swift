//
//  PizzaView.swift
//  fabis-games
//

import RealityKit
import SwiftUI

/// The pizza shop with joystick, hints and the shift timer.
struct PizzaView: View {
    let onExit: () -> Void
    @State private var game: PizzaGame

    init(progress: PlayerProgress, onExit: @escaping () -> Void) {
        self.onExit = onExit
        let game = PizzaGame(extras: progress.pizzaExtras)
        game.onCoins = { progress.addCoins($0) }
        _game = State(initialValue: game)
    }

    var body: some View {
        ZStack {
            RealityView { content in
                content.camera = .virtual
                if let environment = try? await ProceduralTextures.environment(for: .desert) {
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
                PizzaHUD(game: game, onExit: onExit)
            }
        }
        .background(.black)
        .onDisappear { game.stop() }
    }
}

private struct PizzaHUD: View {
    let game: PizzaGame
    let onExit: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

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
                        stat("PIZZEN", "\(game.pizzasServed)")
                        stat("ZEIT", timeText)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("MÜNZEN").font(.caption2.bold()).foregroundStyle(.white.opacity(0.7))
                            CoinLabel(amount: game.coinsEarned).font(.title2.bold())
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.5), in: .rect(cornerRadius: 14))

                    Spacer()
                    if game.phase == .open {
                        Label(hint.text, systemImage: hint.symbol)
                            .font(isCompact ? .subheadline.bold() : .headline)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Color.orange.opacity(0.9), in: .capsule)
                            .animation(.snappy, value: game.task)
                    }
                }
                Spacer()
                HStack(alignment: .bottom) {
                    JoystickControl(size: isCompact ? 150 : 190) { input in
                        game.moveInput = [input.turn, input.pitch]
                    }
                    Spacer()
                }
            }
            .padding(.horizontal, isCompact ? 16 : 28)
            .padding(.vertical, isCompact ? 10 : 20)

            // Feedback at the bottom centre, where it doesn't cover the oven or the counter.
            VStack {
                Spacer()
                if let banner = game.banner {
                    Text(banner.text)
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(banner.isGood ? Color.green.opacity(0.85) : Color.red.opacity(0.8), in: .capsule)
                        .id(banner.id)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.bottom, isCompact ? 30 : 50)
            .animation(.spring(duration: 0.3), value: game.banner)
            .allowsHitTesting(false)

            if game.phase == .closed {
                PizzaResultView(game: game, onExit: onExit)
                    .scaleEffect(isCompact ? 0.85 : 1)
            }
        }
    }

    private var timeText: String {
        let seconds = Int(game.timeLeft.rounded(.up))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private var hint: (text: String, symbol: String) {
        switch game.task {
        case .fetch: ("Hol eine Pizza vom Ofen!", "flame.fill")
        case .waitForOven: ("Der Ofen backt …", "timer")
        case .deliver: ("Bring die Pizza zum Tresen!", "person.fill")
        case .waitForCustomers: ("Warte auf Kunden …", "door.left.hand.open")
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption2.bold()).foregroundStyle(.white.opacity(0.7))
            Text(value).font(.title2.bold()).monospacedDigit()
        }
    }
}

private struct PizzaResultView: View {
    let game: PizzaGame
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "moon.stars.fill")
                .font(.system(size: 44))
                .foregroundStyle(.yellow)
            Text("Feierabend!")
                .font(.system(size: 44, weight: .black, design: .rounded))
            CoinLabel(amount: game.coinsEarned, prefix: "+")
                .font(.title.bold())
            VStack(spacing: 4) {
                HStack { Text("Pizzen verkauft"); Spacer(); Text("\(game.pizzasServed)").bold() }
                HStack { Text("Kunden gegangen"); Spacer(); Text("\(game.customersLost)").bold() }
            }
            .font(.title3)
            .frame(width: 280)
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
