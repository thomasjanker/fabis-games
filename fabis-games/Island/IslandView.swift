//
//  IslandView.swift
//  fabis-games
//

import RealityKit
import SwiftUI

/// The island game with joystick, chop and sail buttons.
struct IslandView: View {
    let onExit: () -> Void
    @State private var game: IslandGame

    init(progress: PlayerProgress, onExit: @escaping () -> Void) {
        self.onExit = onExit
        let game = IslandGame()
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
                    ProgressView().controlSize(.large).tint(.white)
                }
            } else {
                IslandHUD(game: game, onExit: onExit)
            }
        }
        .background(.black)
        .onDisappear { game.stop() }
    }
}

private struct IslandHUD: View {
    let game: IslandGame
    let onExit: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }
    private var scale: CGFloat { isCompact ? 0.8 : 1 }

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
                        stat("INSEL", game.era == .moon ? "MOND" : "\(game.islandNumber)")
                        if game.era != .moon {
                            stat(game.era.resource, "\(game.carried)")
                            stat(game.era.vehicle, "\(game.partsBuilt)/\(game.partsNeeded)")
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
                    if game.phase == .playing || game.phase == .onMoon {
                        Label(hint.text, systemImage: hint.symbol)
                            .font(isCompact ? .subheadline.bold() : .headline)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Color.teal.opacity(0.9), in: .capsule)
                            .animation(.snappy, value: game.task)
                    }
                }
                Spacer()
                HStack(alignment: .bottom, spacing: 16) {
                    JoystickControl(size: isCompact ? 150 : 190) { input in
                        game.moveInput = [input.turn, input.pitch]
                    }
                    Spacer()
                    if game.isNearShipyard && game.partsBuilt > 0 && game.phase == .playing {
                        actionButton(game.era == .space ? "STARTEN" : "ABLEGEN",
                                     symbol: game.era == .space ? "airplane.departure" : "sailboat.fill",
                                     color: game.partsBuilt >= game.partsNeeded ? .green : .orange, action: game.setSail)
                    }
                    if game.phase == .playing {
                        actionButton(game.era.actionTitle, symbol: game.era.actionSymbol,
                                     color: game.canGather ? actionColor : .gray, action: game.gather)
                            .disabled(!game.canGather)
                    }
                }
            }
            .padding(.horizontal, isCompact ? 16 : 28)
            .padding(.vertical, isCompact ? 10 : 20)

            VStack {
                Spacer()
                if let banner = game.banner {
                    Text(banner.text)
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(banner.isGood ? Color.green.opacity(0.85) : Color.red.opacity(0.85), in: .capsule)
                        .id(banner.id)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.bottom, isCompact ? 30 : 50)
            .animation(.spring(duration: 0.3), value: game.banner)
            .allowsHitTesting(false)

            // Travelling through space: the screen goes black for a moment.
            Color.black
                .ignoresSafeArea()
                .opacity(game.phase == .space ? 1 : 0)
                .overlay {
                    if game.phase == .space {
                        Label("Flug zum Mond …", systemImage: "moon.stars.fill")
                            .font(.title.bold())
                            .foregroundStyle(.white)
                    }
                }
                .animation(.easeInOut(duration: 0.6), value: game.phase)
                .allowsHitTesting(false)

            if game.phase == .onMoon {
                VStack {
                    Spacer()
                    HStack(spacing: 14) {
                        Label("Du hast es zum Mond geschafft!", systemImage: "moon.stars.fill")
                            .font(.headline)
                        Button("Nochmal von vorn", systemImage: "arrow.counterclockwise", action: game.restart)
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)
                    }
                    .foregroundStyle(.white)
                    .padding(12)
                    .background(.black.opacity(0.6), in: .capsule)
                }
                .padding(.bottom, isCompact ? 10 : 20)
            }
        }
    }

    private var actionColor: Color {
        switch game.era {
        case .wood: .brown
        case .metal: .gray
        case .energy, .space, .moon: .cyan
        }
    }

    private var hint: (text: String, symbol: String) {
        if game.era == .moon { return ("Lauf über den Mond!", "moon.fill") }
        switch (game.task, game.era) {
        case (.gather, .wood): return ("Fäll Bäume für dein Boot!", "tree.fill")
        case (.gather, .metal): return ("Bau Metall ab für dein Dampfschiff!", "hammer.fill")
        case (.gather, .energy): return ("Sammle Energie für deine Yacht!", "bolt.fill")
        case (.gather, _): return ("Sammle Energie für die Rakete!", "bolt.fill")
        case (.bring, .space), (.bring, .moon): return ("Bring die Energie zur Startrampe!", "bolt.fill")
        case (.bring, _): return ("Bring alles zur Werft!", "hammer.fill")
        case (.travel, .space), (.travel, .moon): return ("Rakete fertig – starte zum Mond!", "airplane.departure")
        case (.travel, _): return ("\(game.era.vehicleName) ist fertig – leg ab!", "sailboat.fill")
        }
    }

    private func actionButton(_ title: String, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 38 * scale, weight: .heavy))
                Text(title)
                    .font(.system(size: 15 * scale, weight: .black, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(width: 120 * scale, height: 120 * scale)
            .background(color.opacity(0.85), in: .circle)
            .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title.capitalized)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption2.bold()).foregroundStyle(.white.opacity(0.7))
            Text(value).font(.title2.bold()).monospacedDigit()
        }
    }
}
