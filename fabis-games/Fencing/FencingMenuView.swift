//
//  FencingMenuView.swift
//  fabis-games
//

import RealityKit
import SwiftUI

/// Whether the player gets help (edge guard and block hints).
enum FencingHelp: String, CaseIterable, Identifiable {
    case on
    case off

    static let storageKey = "fencingHelp"

    var id: String { rawValue }
    var title: String { self == .on ? "An" : "Aus" }
    var systemImage: String { self == .on ? "hand.raised.fill" : "hand.raised.slash.fill" }
}

/// Start screen of the fencing game.
struct FencingMenuView: View {
    let progress: PlayerProgress
    let onStart: () -> Void
    let onBack: () -> Void

    @AppStorage(FencingHelp.storageKey) private var help: FencingHelp = .on
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.1, green: 0.07, blue: 0.16), Color(red: 0.22, green: 0.1, blue: 0.14)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            HStack(spacing: isCompact ? 14 : 24) {
                VStack(spacing: isCompact ? 6 : 12) {
                    HStack(spacing: 12) {
                        BackToHubButton(isCompact: isCompact, action: onBack)
                        Text("FABIS FECHTEN")
                            .font(.system(size: isCompact ? 22 : 34, weight: .black, design: .rounded))
                            .italic()
                            .foregroundStyle(LinearGradient(colors: [.red, .white, .blue], startPoint: .leading, endPoint: .trailing))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    TurntablePreview(modelID: "duel", cameraPosition: [4.2, 2.4, 5.0], cameraTarget: [0, 1.0, 0]) {
                        let pair = Entity()
                        let player = FencerFactory.build(accent: FencerFactory.playerColor)
                        player.root.position = [0, 0, -0.8]
                        player.swordArm.orientation = simd_quatf(angle: -1.5, axis: [1, 0, 0])
                        let opponent = FencerFactory.build(accent: FencerFactory.opponentColor)
                        opponent.root.position = [0, 0, 0.8]
                        opponent.root.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0])
                        opponent.swordArm.orientation = simd_quatf(angle: -1.35, axis: [1, 0, 0])
                        opponent.sword.orientation = simd_quatf(angle: -1.57, axis: [1, 0, 0])
                        pair.addChild(player.root)
                        pair.addChild(opponent.root)
                        return pair
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white.opacity(0.06), in: .rect(cornerRadius: isCompact ? 16 : 24))
                }

                VStack(alignment: .leading, spacing: isCompact ? 8 : 14) {
                    HStack {
                        Text("Regeln")
                            .font(isCompact ? .headline : .title2.bold())
                        Spacer()
                        WalletBadge(coins: progress.coins, isCompact: isCompact)
                    }
                    .foregroundStyle(.white)

                    ScrollView {
                        VStack(alignment: .leading, spacing: isCompact ? 6 : 10) {
                            rule("arrow.up.and.down.and.arrow.left.and.right", "Mit den Pfeilen bewegst du dich auf der Plattform.")
                            rule("figure.fencing", "ANGRIFF stößt den Gegner zurück.")
                            rule("shield.fill", "BLOCKEN gedrückt halten wehrt Angriffe ab.")
                            rule("figure.fall", "Wer von der Plattform fällt, hat verloren.")
                            rule("centsign.circle.fill", "Sieg: +\(FencingGame.winReward) Münzen. Verlieren kostet nichts.")
                        }
                        .padding(.bottom, 4)
                    }
                    .scrollBounceBehavior(.basedOnSize)

                    OptionPicker(title: "Hilfe", options: FencingHelp.allCases, selection: $help, isCompact: isCompact) {
                        ($0.title, $0.systemImage)
                    }
                    if !isCompact {
                        Text("Mit Hilfe fällst du nicht von selbst herunter, und du siehst, wann du blocken musst.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                    }

                    StartButton(isCompact: isCompact, action: onStart)
                }
                .frame(width: isCompact ? 290 : 330)
            }
            .padding(isCompact ? 12 : 24)
        }
    }

    private func rule(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .frame(width: 26)
                .foregroundStyle(.yellow)
            Text(text)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(isCompact ? .caption : .body)
    }
}
