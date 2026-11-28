//
//  MenuView.swift
//  fabis-games
//

import SwiftUI

/// Start screen: choose a car and a track.
struct MenuView: View {
    let progress: PlayerProgress
    @Binding var selectedCar: CarSpec
    @Binding var selectedTrack: TrackSpec
    let onStart: () -> Void

    @AppStorage(SteeringMode.storageKey) private var steeringMode: SteeringMode = .buttons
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
            Text("FABIS RALLYE")
                .font(.system(size: isCompact ? 22 : 34, weight: .black, design: .rounded))
                .italic()
                .foregroundStyle(
                    LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing)
                )
                .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                CarPreviewView(car: selectedCar)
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
                    StatBar(title: "Tempo", value: selectedCar.speedRating, isCompact: isCompact)
                    StatBar(title: "Beschleunigung", value: selectedCar.accelerationRating, isCompact: isCompact)
                    StatBar(title: "Kurven", value: selectedCar.handlingRating, isCompact: isCompact)
                    StatBar(title: "Gelände", value: selectedCar.offroadRating, isCompact: isCompact)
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
        let cars = CarSpec.all
        guard let index = cars.firstIndex(of: selectedCar) else { return }
        selectedCar = cars[(index + offset + cars.count) % cars.count]
    }

    // MARK: - Track

    private var trackSelection: some View {
        VStack(alignment: .leading, spacing: isCompact ? 8 : 12) {
            HStack {
                Text("Strecke")
                    .font(isCompact ? .headline : .title2.bold())
                Spacer()
                CoinLabel(amount: progress.coins)
                    .font(isCompact ? .headline : .title3.bold())
                    .padding(.horizontal, isCompact ? 10 : 14)
                    .padding(.vertical, isCompact ? 4 : 6)
                    .background(.black.opacity(0.35), in: .capsule)
            }
            .foregroundStyle(.white)

            // Scrolls if the screen is too small; the start button below always stays visible.
            ScrollView {
                VStack(alignment: .leading, spacing: isCompact ? 8 : 12) {
                    ForEach(TrackSpec.all) { track in
                        Button {
                            selectedTrack = track
                        } label: {
                            TrackCard(track: track, isSelected: track == selectedTrack,
                                      isLocked: !progress.isUnlocked(track), isCompact: isCompact)
                        }
                        .buttonStyle(.plain)
                    }
                    steeringPicker
                        .padding(.top, isCompact ? 0 : 8)
                        .padding(.bottom, 2)
                }
            }
            .scrollBounceBehavior(.basedOnSize)

            actionButton
        }
    }

    /// Lets the player choose between arrows, steering wheel and tilting.
    private var steeringPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Lenkung")
                .font(isCompact ? .subheadline.bold() : .headline)
                .foregroundStyle(.white)
            HStack(spacing: 8) {
                ForEach(SteeringMode.allCases) { mode in
                    let isSelected = mode == steeringMode
                    Button {
                        steeringMode = mode
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: mode.systemImage)
                                .font(isCompact ? .body : .title3)
                            Text(mode.title)
                                .font(.caption.bold())
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, isCompact ? 5 : 8)
                        .foregroundStyle(isSelected ? .black : .white)
                        .background(isSelected ? AnyShapeStyle(.yellow) : AnyShapeStyle(.white.opacity(0.12)), in: .rect(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    /// Starts the race, or offers to buy the selected car or track first.
    @ViewBuilder
    private var actionButton: some View {
        if !progress.isUnlocked(selectedCar) {
            purchaseButton(title: "Auto kaufen", price: selectedCar.price) {
                progress.buy(selectedCar)
            }
        } else if !progress.isUnlocked(selectedTrack) {
            purchaseButton(title: "Strecke kaufen", price: selectedTrack.price) {
                progress.buy(selectedTrack)
            }
        } else {
            Button(action: onStart) {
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

    private func purchaseButton(title: String, price: Int, buy: @escaping () -> Void) -> some View {
        let canAfford = progress.coins >= price
        return Button(action: buy) {
            VStack(spacing: 2) {
                HStack(spacing: 10) {
                    Text(title)
                    CoinLabel(amount: price)
                }
                .font(isCompact ? .title3.bold() : .title2.bold())
                if !canAfford {
                    Text("Noch \(price - progress.coins) Münzen sammeln")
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

/// Lock symbol with the price of something that still has to be bought.
private struct LockedBadge: View {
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
private struct StatBar: View {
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
    MenuView(progress: PlayerProgress(), selectedCar: .constant(CarSpec.all[0]), selectedTrack: .constant(TrackSpec.all[0])) {}
}
