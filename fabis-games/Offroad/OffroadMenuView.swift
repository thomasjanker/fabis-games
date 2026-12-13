//
//  OffroadMenuView.swift
//  fabis-games
//

import SwiftUI

/// A one-time purchase for the off-road game.
enum OffroadExtra: String, CaseIterable, Identifiable {
    case parachute
    case jet

    var id: String { rawValue }
    var itemID: String { "offroad.\(rawValue)" }

    var title: String {
        switch self {
        case .parachute: "Fallschirm"
        case .jet: "Düsenantrieb"
        }
    }

    var effect: String {
        switch self {
        case .parachute: "Schwebe sicher von Klippen hinunter."
        case .jet: "Halte DÜSE gedrückt: Feuer aus dem Heck, viel schneller und weiter fliegen."
        }
    }

    var systemImage: String {
        switch self {
        case .parachute: "umbrella.fill"
        case .jet: "flame.fill"
        }
    }

    var price: Int {
        switch self {
        case .parachute: 400
        case .jet: 700
        }
    }
}

extension PlayerProgress {
    func isUnlocked(_ extra: OffroadExtra) -> Bool {
        isUnlocked(item: extra.itemID, price: extra.price)
    }
}

/// Start screen of the off-road game: vehicle, landscape and extras.
struct OffroadMenuView: View {
    let progress: PlayerProgress
    @Binding var selectedCar: CarSpec
    @Binding var selectedLand: OffroadLand
    let onStart: () -> Void
    let onBack: () -> Void

    @AppStorage(SteeringMode.storageKey) private var steeringMode: SteeringMode = .buttons
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.08, green: 0.14, blue: 0.1), Color(red: 0.22, green: 0.16, blue: 0.08)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            HStack(spacing: isCompact ? 14 : 24) {
                carSelection
                options
                    .frame(width: isCompact ? 290 : 340)
            }
            .padding(isCompact ? 12 : 24)
        }
    }

    // MARK: - Vehicle

    private var carSelection: some View {
        VStack(spacing: isCompact ? 6 : 12) {
            HStack(spacing: 12) {
                BackToHubButton(isCompact: isCompact, action: onBack)
                Text("FABIS OFFROAD")
                    .font(.system(size: isCompact ? 22 : 34, weight: .black, design: .rounded))
                    .italic()
                    .foregroundStyle(LinearGradient(colors: [.yellow, .green], startPoint: .leading, endPoint: .trailing))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                CarPreviewView(car: selectedCar)
                    .id(selectedCar.id)
                if !progress.isUnlocked(selectedCar) {
                    VStack {
                        LockedBadge(price: selectedCar.price)
                            .font(isCompact ? .headline : .title3.bold())
                            .padding(.top, isCompact ? 8 : 16)
                        Spacer()
                    }
                }
                HStack {
                    arrowButton("chevron.left", label: "Vorheriges Auto") { switchCar(by: -1) }
                    Spacer()
                    arrowButton("chevron.right", label: "Nächstes Auto") { switchCar(by: 1) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white.opacity(0.05), in: .rect(cornerRadius: isCompact ? 16 : 24))

            HStack(alignment: .center, spacing: isCompact ? 12 : 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedCar.name)
                        .font(isCompact ? .headline : .title.bold())
                    Text(selectedCar.tagline)
                        .font(isCompact ? .caption : .subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(minWidth: isCompact ? 120 : 180, alignment: .leading)

                VStack(spacing: isCompact ? 3 : 6) {
                    StatBar(title: "Tempo", value: Double((selectedCar.topSpeedKmh - 90) / 70), isCompact: isCompact)
                    StatBar(title: "Beschleunigung", value: selectedCar.accelerationRating, isCompact: isCompact)
                    StatBar(title: "Kurven", value: selectedCar.handlingRating, isCompact: isCompact)
                    StatBar(title: "Robust", value: selectedCar.bodyStyle == .monster ? 1 : 0.55, isCompact: isCompact)
                }
            }
            .foregroundStyle(.white)
        }
    }

    private func arrowButton(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(isCompact ? .title3.bold() : .title.bold())
                .frame(width: isCompact ? 40 : 56, height: isCompact ? 40 : 56)
                .background(.ultraThinMaterial, in: .circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(isCompact ? 6 : 12)
        .accessibilityLabel(label)
    }

    private func switchCar(by offset: Int) {
        let cars = CarSpec.offroadCars
        guard let index = cars.firstIndex(of: selectedCar) else { return }
        selectedCar = cars[(index + offset + cars.count) % cars.count]
    }

    // MARK: - Landscape, extras and rules

    private var options: some View {
        VStack(alignment: .leading, spacing: isCompact ? 8 : 12) {
            HStack {
                Text("Gelände")
                    .font(isCompact ? .headline : .title2.bold())
                Spacer()
                WalletBadge(coins: progress.coins, isCompact: isCompact)
            }
            .foregroundStyle(.white)

            ScrollView {
                VStack(alignment: .leading, spacing: isCompact ? 8 : 12) {
                    ForEach(OffroadLand.allCases) { land in
                        Button {
                            selectedLand = land
                        } label: {
                            LandCard(land: land, isSelected: land == selectedLand,
                                     isLocked: !progress.isUnlocked(item: land.itemID, price: land.price), isCompact: isCompact)
                        }
                        .buttonStyle(.plain)
                    }

                    Text("Extras")
                        .font(isCompact ? .subheadline.bold() : .headline)
                        .foregroundStyle(.white)
                        .padding(.top, 4)
                    ForEach(OffroadExtra.allCases) { extra in
                        extraRow(extra)
                    }

                    rules
                    OptionPicker(title: "Lenkung", options: SteeringMode.allCases, selection: $steeringMode, isCompact: isCompact) {
                        ($0.title, $0.systemImage)
                    }
                    .padding(.bottom, 2)
                }
            }
            .scrollBounceBehavior(.basedOnSize)

            actionButton
        }
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: isCompact ? 6 : 10) {
            rule("flag.fill", "Fahr zu allen 5 Zielen – jedes bringt +\(OffroadGame.goalBonus) Münzen.")
            rule("centsign.circle.fill", "Die Münzen zeigen dir den Weg nach oben.")
            rule("mountain.2.fill", "Auf Stein kannst du fahren – aber Felswände kommst du nicht hoch.")
            rule("flame.fill", "Fällst du eine Felswand hinunter, explodiert dein Auto!")
            rule("slider.vertical.3", "Schieb den Fahrtregler hoch, dann hält das Auto das Tempo. Bremse stellt ihn auf 0.")
        }
        .padding(isCompact ? 8 : 12)
        .background(Color(red: 0.2, green: 0.45, blue: 0.15).opacity(0.6), in: .rect(cornerRadius: 16))
    }

    private func rule(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .frame(width: 24)
                .foregroundStyle(.yellow)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(isCompact ? .caption : .subheadline)
        .foregroundStyle(.white)
    }

    /// One extra with its effect and a buy button (or a tick once bought).
    private func extraRow(_ extra: OffroadExtra) -> some View {
        let owned = progress.isUnlocked(extra)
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

    /// Starts the drive, or offers to buy the selected vehicle or landscape first.
    @ViewBuilder
    private var actionButton: some View {
        if !progress.isUnlocked(selectedCar) {
            PurchaseButton(title: "Auto kaufen", price: selectedCar.price, coins: progress.coins, isCompact: isCompact) {
                progress.buy(selectedCar)
            }
        } else if !progress.isUnlocked(item: selectedLand.itemID, price: selectedLand.price) {
            PurchaseButton(title: "Gelände kaufen", price: selectedLand.price, coins: progress.coins, isCompact: isCompact) {
                progress.buy(item: selectedLand.itemID, price: selectedLand.price)
            }
        } else {
            StartButton(isCompact: isCompact, action: onStart)
        }
    }
}

private struct LandCard: View {
    let land: OffroadLand
    let isSelected: Bool
    let isLocked: Bool
    var isCompact = false

    var body: some View {
        HStack(spacing: isCompact ? 10 : 14) {
            Image(systemName: land.systemImage)
                .font(isCompact ? .title3 : .title)
                .frame(width: isCompact ? 38 : 56, height: isCompact ? 38 : 56)
                .background(.black.opacity(0.25), in: .rect(cornerRadius: isCompact ? 8 : 12))
            VStack(alignment: .leading, spacing: isCompact ? 1 : 3) {
                Text(land.name)
                    .font(isCompact ? .subheadline.bold() : .headline)
                if !isCompact {
                    Text(land.tagline)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                }
                if isLocked {
                    LockedBadge(price: land.price)
                        .font(.caption.bold())
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(isCompact ? 6 : 10)
        .background(themeColor.opacity(isSelected ? 0.9 : 0.35), in: .rect(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(.white, lineWidth: isSelected ? 3 : 0)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var themeColor: Color {
        switch land {
        case .mountains: Color(red: 0.2, green: 0.5, blue: 0.2)
        case .beach: Color(red: 0.1, green: 0.5, blue: 0.7)
        case .canyon: Color(red: 0.75, green: 0.35, blue: 0.15)
        }
    }
}

#Preview(traits: .landscapeLeft) {
    OffroadMenuView(progress: PlayerProgress(), selectedCar: .constant(.offroader), selectedLand: .constant(.mountains), onStart: {}, onBack: {})
}
