//
//  IslandMenuView.swift
//  fabis-games
//

import RealityKit
import SwiftUI

/// Start screen of the island game.
struct IslandMenuView: View {
    let progress: PlayerProgress
    let onStart: () -> Void
    let onBack: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.02, green: 0.3, blue: 0.45), Color(red: 0.15, green: 0.6, blue: 0.6)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            HStack(spacing: isCompact ? 14 : 24) {
                VStack(spacing: isCompact ? 6 : 12) {
                    HStack(spacing: 12) {
                        BackToHubButton(isCompact: isCompact, action: onBack)
                        Text("HOLZFÄLLER-INSEL")
                            .font(.system(size: isCompact ? 22 : 34, weight: .black, design: .rounded))
                            .italic()
                            .foregroundStyle(LinearGradient(colors: [.yellow, .green], startPoint: .leading, endPoint: .trailing))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    TurntablePreview(modelID: "lumberjack", cameraPosition: [3.2, 2.2, 3.8], cameraTarget: [0, 1.0, 0]) {
                        let rig = IslandModels.lumberjack()
                        for log in rig.logs.prefix(3) { log.isEnabled = true }
                        return rig.root
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: isCompact ? 16 : 24))
                }

                VStack(alignment: .leading, spacing: isCompact ? 8 : 14) {
                    HStack {
                        Text("So geht's")
                            .font(isCompact ? .headline : .title2.bold())
                        Spacer()
                        WalletBadge(coins: progress.coins, isCompact: isCompact)
                    }
                    .foregroundStyle(.white)

                    ScrollView {
                        VStack(alignment: .leading, spacing: isCompact ? 6 : 10) {
                            rule("tree.fill", "Lauf zu einem Baum und drück HACKEN – nach \(IslandGame.hitsPerTree) Schlägen fällt er. +\(IslandGame.coinsPerTree) Münzen!")
                            rule("hammer.fill", "Bring das Holz zur Werft am Strand. Daraus wird Brett für Brett ein Boot.")
                            rule("sailboat.fill", "Ist das Boot fertig, leg ab und fahr zur nächsten Insel.")
                            rule("drop.fill", "Vorsicht: Ein halb fertiges Boot versinkt unterwegs!")
                            rule("arrow.up.right", "Die nächste Insel ist immer weiter weg – du brauchst immer mehr.")
                            rule("ferry.fill", "Ab Insel 5 baust du Metall ab und fährst Dampfschiff.")
                            rule("bolt.fill", "Ab Insel 10 sammelst du Energie-Kristalle für eine Yacht.")
                            rule("moon.stars.fill", "Auf Insel 15 baust du eine Rakete – und fliegst zum Mond!")
                            rule("centsign.circle.fill", "Jede neue Insel bringt 10 Münzen × Inselnummer, der Mond \(IslandGame.moonBonus)!")
                            let record = UserDefaults.standard.integer(forKey: IslandGame.recordKey)
                            if record > 1 {
                                rule("trophy.fill", "Dein Rekord: Insel \(record)")
                            }
                        }
                        .padding(.bottom, 4)
                    }
                    .scrollBounceBehavior(.basedOnSize)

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
