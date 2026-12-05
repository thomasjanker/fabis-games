//
//  PizzaMenuView.swift
//  fabis-games
//

import RealityKit
import SwiftUI

/// Start screen of the pizza shop.
struct PizzaMenuView: View {
    let progress: PlayerProgress
    let onStart: () -> Void
    let onBack: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.35, green: 0.08, blue: 0.05), Color(red: 0.75, green: 0.35, blue: 0.08)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            HStack(spacing: isCompact ? 14 : 24) {
                VStack(spacing: isCompact ? 6 : 12) {
                    HStack(spacing: 12) {
                        BackToHubButton(isCompact: isCompact, action: onBack)
                        Text("FABIS PIZZALADEN")
                            .font(.system(size: isCompact ? 22 : 34, weight: .black, design: .rounded))
                            .italic()
                            .foregroundStyle(LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    let extras = progress.pizzaExtras
                    TurntablePreview(modelID: "chef-" + extras.map(\.rawValue).sorted().joined(separator: "-"),
                                     cameraPosition: [3.0, 2.2, 3.6], cameraTarget: [0, 1.0, 0]) {
                        let chef = PizzaModels.chef(withSkates: extras.contains(.rollerSkates), withTray: extras.contains(.bigTray))
                        chef.hands.addChild(PizzaModels.pizza())
                        return chef.root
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
                            rule("flame.fill", "Der Ofen backt die Pizzen von selbst.")
                            rule("gamecontroller.fill", "Lauf mit dem Joystick zum Ofen – du nimmst die Pizza automatisch.")
                            rule("person.3.fill", "Bring sie zu den Kunden am Tresen.")
                            rule("centsign.circle.fill", "Jede verkaufte Pizza: +\(PizzaGame.coinsPerPizza) Münzen.")
                            rule("hourglass", "Beeil dich: Wer zu lange wartet, geht wieder. Eine Schicht dauert 2 Minuten.")

                            Text("Extras")
                                .font(isCompact ? .subheadline.bold() : .headline)
                                .foregroundStyle(.white)
                                .padding(.top, isCompact ? 4 : 8)
                            ForEach(PizzaExtra.allCases) { extra in
                                extraRow(extra)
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

    /// One extra with its effect and a buy button (or a tick once bought).
    private func extraRow(_ extra: PizzaExtra) -> some View {
        let owned = progress.isUnlocked(item: extra.itemID, price: extra.price)
        let canAfford = progress.coins >= extra.price
        return HStack(spacing: 10) {
            Image(systemName: extra.systemImage)
                .font(isCompact ? .body : .title3)
                .frame(width: 30)
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 1) {
                Text(extra.title).font(isCompact ? .caption.bold() : .subheadline.bold())
                Text(extra.effect).font(isCompact ? .caption2 : .caption).foregroundStyle(.white.opacity(0.8))
            }
            .foregroundStyle(.white)
            Spacer(minLength: 4)
            if owned {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.green)
                    .accessibilityLabel("Gekauft")
            } else {
                Button {
                    progress.buy(item: extra.itemID, price: extra.price)
                } label: {
                    CoinLabel(amount: extra.price)
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(canAfford ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.white.opacity(0.15)), in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled(!canAfford)
                .accessibilityLabel("\(extra.title) kaufen für \(extra.price) Münzen")
            }
        }
        .padding(isCompact ? 6 : 8)
        .background(.black.opacity(0.2), in: .rect(cornerRadius: 12))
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
