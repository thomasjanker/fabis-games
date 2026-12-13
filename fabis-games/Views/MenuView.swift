//
//  MenuView.swift
//  fabis-games
//

import SwiftUI

/// Rally on a track, or free off-road driving through the mountains.
enum RallyMode: String, CaseIterable, Identifiable {
    case rally
    case offroad

    static let storageKey = "rallyMode"

    var id: String { rawValue }
    var title: String { self == .rally ? "Rallye" : "Offroad" }
    var systemImage: String { self == .rally ? "flag.checkered" : "mountain.2.fill" }
}

/// Start screen: choose a car and a track.
struct MenuView: View {
    let progress: PlayerProgress
    @Binding var selectedCar: CarSpec
    @Binding var selectedTrack: TrackSpec
    let onStart: () -> Void
    let onStartOffroad: () -> Void
    let onBack: () -> Void

    @AppStorage(RallyMode.storageKey) private var mode: RallyMode = .rally
    private var isOffroad: Bool { mode == .offroad }
    /// The car shown on the left: the chosen rally car or the off-road vehicle.
    private var shownCar: CarSpec { isOffroad ? .offroader : selectedCar }

    @AppStorage(SteeringMode.storageKey) private var steeringMode: SteeringMode = .buttons
    @AppStorage(ObstacleSetting.rallyKey) private var obstacles: ObstacleSetting = .on
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// iPhones in landscape have little height, so everything gets smaller there.
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.08, green: 0.09, blue: 0.13), Color(red: 0.18, green: 0.12, blue: 0.10)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            HStack(spacing: isCompact ? 14 : 24) {
                carSelection
                trackSelection
                    .frame(width: isCompact ? 290 : 330)
            }
            .padding(isCompact ? 12 : 24)
        }
    }

    // MARK: - Car

    private var carSelection: some View {
        VStack(spacing: isCompact ? 6 : 12) {
            HStack(spacing: 12) {
                BackToHubButton(isCompact: isCompact, action: onBack)
                Text(isOffroad ? "FABIS OFFROAD" : "FABIS RALLYE")
                    .font(.system(size: isCompact ? 22 : 34, weight: .black, design: .rounded))
                    .italic()
                    .foregroundStyle(
                        LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing)
                    )
                Spacer(minLength: 8)
                if !isOffroad {
                    jumpShop
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                CarPreviewView(car: shownCar)
                    .id(shownCar.id)
                if !isOffroad && !progress.isUnlocked(selectedCar) {
                    VStack {
                        LockedBadge(price: selectedCar.price)
                            .font(isCompact ? .headline : .title3.bold())
                            .padding(.top, isCompact ? 8 : 16)
                        Spacer()
                    }
                }
                if !isOffroad {
                    HStack {
                        arrowButton("chevron.left", label: "Vorheriges Auto") { switchCar(by: -1) }
                        Spacer()
                        arrowButton("chevron.right", label: "Nächstes Auto") { switchCar(by: 1) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white.opacity(0.05), in: .rect(cornerRadius: isCompact ? 16 : 24))

            HStack(alignment: .center, spacing: isCompact ? 12 : 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(shownCar.name)
                        .font(isCompact ? .headline : .title.bold())
                    Text(shownCar.tagline)
                        .font(isCompact ? .caption : .subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(minWidth: isCompact ? 120 : 180, alignment: .leading)

                VStack(spacing: isCompact ? 3 : 6) {
                    StatBar(title: "Tempo", value: shownCar.speedRating, isCompact: isCompact)
                    StatBar(title: "Beschleunigung", value: shownCar.accelerationRating, isCompact: isCompact)
                    StatBar(title: "Kurven", value: shownCar.handlingRating, isCompact: isCompact)
                    StatBar(title: "Gelände", value: shownCar.offroadRating, isCompact: isCompact)
                }
            }
            .foregroundStyle(.white)
        }
    }

    /// One-time purchase of the jump; shows a tick once bought.
    @ViewBuilder
    private var jumpShop: some View {
        if progress.isUnlocked(item: RaceGame.jumpItemID, price: RaceGame.jumpPrice) {
            Label("Sprung", systemImage: "checkmark.circle.fill")
                .font(isCompact ? .caption.bold() : .headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, isCompact ? 6 : 8)
                .background(.green.opacity(0.6), in: .capsule)
                .accessibilityLabel("Sprung gekauft")
        } else {
            let canAfford = progress.coins >= RaceGame.jumpPrice
            Button {
                progress.buy(item: RaceGame.jumpItemID, price: RaceGame.jumpPrice)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.forward.circle.fill")
                    Text(isCompact ? "Sprung" : "Sprung kaufen")
                        .lineLimit(1)
                    CoinLabel(amount: RaceGame.jumpPrice)
                }
                .font(isCompact ? .caption.bold() : .headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, isCompact ? 6 : 8)
                .background(canAfford ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.white.opacity(0.15)), in: .capsule)
            }
            .buttonStyle(.plain)
            .disabled(!canAfford)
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
        let cars = CarSpec.all
        guard let index = cars.firstIndex(of: selectedCar) else { return }
        selectedCar = cars[(index + offset + cars.count) % cars.count]
    }

    // MARK: - Track

    private var trackSelection: some View {
        VStack(alignment: .leading, spacing: isCompact ? 8 : 12) {
            HStack {
                Text(isOffroad ? "Bergland" : "Strecke")
                    .font(isCompact ? .headline : .title2.bold())
                Spacer()
                WalletBadge(coins: progress.coins, isCompact: isCompact)
            }
            .foregroundStyle(.white)

            // Scrolls if the screen is too small; the start button below always stays visible.
            ScrollView {
                VStack(alignment: .leading, spacing: isCompact ? 8 : 12) {
                    OptionPicker(title: "Modus", options: RallyMode.allCases, selection: $mode, isCompact: isCompact) {
                        ($0.title, $0.systemImage)
                    }
                    if isOffroad {
                        offroadRules
                    } else {
                        ForEach(TrackSpec.all) { track in
                            Button {
                                selectedTrack = track
                            } label: {
                                TrackCard(track: track, isSelected: track == selectedTrack,
                                          isLocked: !progress.isUnlocked(track), isCompact: isCompact)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    steeringPicker
                        .padding(.top, isCompact ? 0 : 8)
                    if !isOffroad {
                        OptionPicker(title: "Tiere", options: ObstacleSetting.allCases, selection: $obstacles, isCompact: isCompact) {
                            ($0.title, $0.systemImage)
                        }
                    }
                }
                .padding(.bottom, 2)
            }
            .scrollBounceBehavior(.basedOnSize)

            actionButton
        }
    }

    /// Lets the player choose between arrows, steering wheel and tilting.
    private var steeringPicker: some View {
        OptionPicker(title: "Lenkung", options: SteeringMode.allCases, selection: $steeringMode, isCompact: isCompact) {
            ($0.title, $0.systemImage)
        }
    }

    /// What to do in the mountains.
    private var offroadRules: some View {
        VStack(alignment: .leading, spacing: isCompact ? 6 : 10) {
            rule("mountain.2.fill", "Fahr auf alle 5 Gipfel – jeder Gipfel bringt +\(OffroadGame.summitBonus) Münzen.")
            rule("centsign.circle.fill", "Die Münzen zeigen dir den Weg nach oben.")
            rule("exclamationmark.triangle.fill", "Auf grauem Fels ist es zu steil: Da rutschst du ab.")
            rule("flame.fill", "Rutschst du zu lange, explodiert dein Auto!")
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

    /// Starts the race, or offers to buy the selected car or track first.
    @ViewBuilder
    private var actionButton: some View {
        if isOffroad {
            StartButton(isCompact: isCompact, action: onStartOffroad)
        } else if !progress.isUnlocked(selectedCar) {
            PurchaseButton(title: "Auto kaufen", price: selectedCar.price, coins: progress.coins, isCompact: isCompact) {
                progress.buy(selectedCar)
            }
        } else if !progress.isUnlocked(selectedTrack) {
            PurchaseButton(title: "Strecke kaufen", price: selectedTrack.price, coins: progress.coins, isCompact: isCompact) {
                progress.buy(selectedTrack)
            }
        } else {
            StartButton(isCompact: isCompact, action: onStart)
        }
    }
}

private struct TrackCard: View {
    let track: TrackSpec
    let isSelected: Bool
    let isLocked: Bool
    var isCompact = false

    var body: some View {
        HStack(spacing: isCompact ? 10 : 14) {
            TrackMapView(track: track)
                .frame(width: isCompact ? 38 : 70, height: isCompact ? 38 : 70)
                .padding(isCompact ? 4 : 6)
                .background(.black.opacity(0.25), in: .rect(cornerRadius: isCompact ? 8 : 12))

            VStack(alignment: .leading, spacing: isCompact ? 1 : 3) {
                Text(track.name)
                    .font(isCompact ? .subheadline.bold() : .headline)
                if !isCompact {
                    Text(track.tagline)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                }
                if isLocked {
                    LockedBadge(price: track.price)
                        .font(.caption.bold())
                } else {
                    Text("\(track.laps) Runden")
                        .font(.caption2.bold())
                        .foregroundStyle(.white.opacity(0.7))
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
        switch track.theme {
        case .forest: Color(red: 0.15, green: 0.45, blue: 0.2)
        case .desert: Color(red: 0.75, green: 0.45, blue: 0.15)
        case .snow: Color(red: 0.3, green: 0.5, blue: 0.75)
        }
    }
}

#Preview(traits: .landscapeLeft) {
    MenuView(progress: PlayerProgress(), selectedCar: .constant(CarSpec.all[0]), selectedTrack: .constant(TrackSpec.all[0]), onStart: {}, onStartOffroad: {}, onBack: {})
}
