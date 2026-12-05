//
//  SnowboardMenuView.swift
//  fabis-games
//

import SwiftUI

/// Start screen of the snowboard game.
struct SnowboardMenuView: View {
    let progress: PlayerProgress
    let onStart: () -> Void
    let onBack: () -> Void

    @AppStorage(SnowboardSteering.storageKey) private var steering: SnowboardSteering = .buttons
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.08, green: 0.15, blue: 0.3), Color(red: 0.35, green: 0.55, blue: 0.75)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            HStack(spacing: isCompact ? 14 : 24) {
                VStack(spacing: isCompact ? 6 : 12) {
                    HStack(spacing: 12) {
                        BackToHubButton(isCompact: isCompact, action: onBack)
                        Text("FABIS SNOWBOARD")
                            .font(.system(size: isCompact ? 22 : 34, weight: .black, design: .rounded))
                            .italic()
                            .foregroundStyle(LinearGradient(colors: [.white, .cyan], startPoint: .leading, endPoint: .trailing))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 8)
                        rocketShop
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    TurntablePreview(modelID: hasRocket ? "snowboarder-rocket" : "snowboarder", cameraPosition: [3.2, 2.0, 3.8], cameraTarget: [0, 0.8, 0]) {
                        SnowboarderFactory.build(withRocket: hasRocket).root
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
                            rule("figure.snowboarding", "Fahr den Berg hinunter bis ins Ziel.")
                            rule("arrow.left.arrow.right", "Lenke nach links und rechts zu den Rampen.")
                            rule("arrow.up.right", "Über eine Rampe fahren = großer Sprung.")
                            rule("centsign.circle.fill", "Jede gesprungene Rampe: +\(SnowboardGame.coinsPerRamp) Münzen.")
                            rule("arrow.up.circle.fill", "SPRUNG macht kleine Hüpfer zwischendurch.")
                            rule("flame.fill", "Mit dem Raketen-Rucksack (\(SnowboardGame.rocketPrice) Münzen) wirst du superschnell und springst weiter.")
                        }
                        .padding(.bottom, 4)
                    }
                    .scrollBounceBehavior(.basedOnSize)

                    OptionPicker(title: "Lenkung", options: SnowboardSteering.allCases, selection: $steering, isCompact: isCompact) {
                        ($0.title, $0.systemImage)
                    }
                    StartButton(isCompact: isCompact, action: onStart)
                }
                .frame(width: isCompact ? 290 : 330)
            }
            .padding(isCompact ? 12 : 24)
        }
    }

    private var hasRocket: Bool {
        progress.isUnlocked(item: SnowboardGame.rocketItemID, price: SnowboardGame.rocketPrice)
    }

    /// One-time purchase of the rocket backpack.
    @ViewBuilder
    private var rocketShop: some View {
        if hasRocket {
            Label("Rakete", systemImage: "checkmark.circle.fill")
                .font(isCompact ? .caption.bold() : .headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, isCompact ? 6 : 8)
                .background(.green.opacity(0.6), in: .capsule)
                .accessibilityLabel("Rakete gekauft")
        } else {
            let canAfford = progress.coins >= SnowboardGame.rocketPrice
            Button {
                progress.buy(item: SnowboardGame.rocketItemID, price: SnowboardGame.rocketPrice)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                    Text(isCompact ? "Rakete" : "Rakete kaufen")
                        .lineLimit(1)
                    CoinLabel(amount: SnowboardGame.rocketPrice)
                }
                .font(isCompact ? .caption.bold() : .headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, isCompact ? 6 : 8)
                .background(canAfford ? AnyShapeStyle(Color.red) : AnyShapeStyle(.white.opacity(0.15)), in: .capsule)
            }
            .buttonStyle(.plain)
            .disabled(!canAfford)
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
