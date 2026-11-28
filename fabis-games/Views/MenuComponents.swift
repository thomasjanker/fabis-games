//
//  MenuComponents.swift
//  fabis-games
//
//  Small building blocks shared by the menus of all games.
//

import SwiftUI

/// Lock symbol with the price of something that still has to be bought.
struct LockedBadge: View {
    let price: Int

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill")
            CoinLabel(amount: price)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(.black.opacity(0.55), in: .capsule)
    }
}

/// A labelled horizontal bar showing a car property from 0 to 1.
struct StatBar: View {
    let title: String
    let value: Double
    var isCompact = false

    var body: some View {
        HStack {
            Text(title)
                .font(isCompact ? .caption2.bold() : .caption.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: isCompact ? 85 : 110, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.15))
                    Capsule()
                        .fill(LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing))
                        .frame(width: proxy.size.width * min(max(value, 0.05), 1))
                }
            }
            .frame(height: isCompact ? 6 : 8)
        }
        .animation(.spring(duration: 0.4), value: value)
    }
}

/// Big orange "Los geht's!" button.
struct StartButton: View {
    var isCompact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Los geht's!", systemImage: "flag.checkered")
                .font(isCompact ? .title3.bold() : .title2.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, isCompact ? 10 : 16)
                .background(
                    LinearGradient(colors: [.orange, .red], startPoint: .leading, endPoint: .trailing),
                    in: .rect(cornerRadius: 18)
                )
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }
}

/// Buy button that greys out and tells how many coins are missing.
struct PurchaseButton: View {
    let title: String
    let price: Int
    let coins: Int
    var isCompact = false
    let buy: () -> Void

    var body: some View {
        let canAfford = coins >= price
        Button(action: buy) {
            VStack(spacing: 2) {
                HStack(spacing: 10) {
                    Text(title)
                    CoinLabel(amount: price)
                }
                .font(isCompact ? .title3.bold() : .title2.bold())
                if !canAfford {
                    Text("Noch \(price - coins) Münzen sammeln")
                        .font(.caption.bold())
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, isCompact ? (canAfford ? 10 : 5) : (canAfford ? 16 : 9))
            .background(
                canAfford
                    ? AnyShapeStyle(LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing))
                    : AnyShapeStyle(.white.opacity(0.15)),
                in: .rect(cornerRadius: 18)
            )
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .disabled(!canAfford)
    }
}

/// A row of icon buttons to pick one option, e.g. the steering mode.
struct OptionPicker<Option: Hashable & Identifiable>: View {
    let title: String
    let options: [Option]
    @Binding var selection: Option
    var isCompact = false
    let label: (Option) -> (title: String, systemImage: String)

    var body: some View {
        // On small screens the title sits next to the buttons to save height.
        if isCompact {
            HStack(spacing: 6) {
                Text(title)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 66, alignment: .leading)
                buttons
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)
                buttons
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: isCompact ? 6 : 8) {
            ForEach(options) { option in
                let isSelected = option == selection
                let info = label(option)
                Button {
                    selection = option
                } label: {
                    Group {
                        if isCompact {
                            HStack(spacing: 4) {
                                Image(systemName: info.systemImage)
                                Text(info.title)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                            .font(.caption.bold())
                        } else {
                            VStack(spacing: 4) {
                                Image(systemName: info.systemImage)
                                    .font(.title3)
                                Text(info.title)
                                    .font(.caption.bold())
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, isCompact ? 7 : 8)
                    .padding(.horizontal, isCompact ? 4 : 0)
                    .foregroundStyle(isSelected ? .black : .white)
                    .background(isSelected ? AnyShapeStyle(.yellow) : AnyShapeStyle(.white.opacity(0.12)),
                                in: .rect(cornerRadius: isCompact ? 10 : 12))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityLabel("\(title): \(info.title)")
            }
        }
    }
}

/// Coin balance in a dark capsule.
struct WalletBadge: View {
    let coins: Int
    var isCompact = false

    var body: some View {
        CoinLabel(amount: coins)
            .font(isCompact ? .headline : .title3.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, isCompact ? 10 : 14)
            .padding(.vertical, isCompact ? 4 : 6)
            .background(.black.opacity(0.35), in: .capsule)
    }
}

/// Back button leading to the game collection.
struct BackToHubButton: View {
    var isCompact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.backward")
                .font(isCompact ? .headline : .title3.bold())
                .frame(width: isCompact ? 34 : 44, height: isCompact ? 34 : 44)
                .background(.white.opacity(0.12), in: .circle)
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Zurück zur Spieleauswahl")
    }
}
