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

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.08, green: 0.09, blue: 0.13), Color(red: 0.18, green: 0.12, blue: 0.10)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            HStack(spacing: 24) {
                carSelection
                trackSelection
                    .frame(width: 330)
            }
            .padding(24)
        }
    }

    // MARK: - Car

    private var carSelection: some View {
        VStack(spacing: 12) {
            Text("FABIS RALLYE")
                .font(.system(size: 34, weight: .black, design: .rounded))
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
                            .font(.title3.bold())
                            .padding(.top, 16)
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
            .background(.white.opacity(0.05), in: .rect(cornerRadius: 24))

            HStack(alignment: .center, spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedCar.name)
                        .font(.title.bold())
                    Text(selectedCar.tagline)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(minWidth: 180, alignment: .leading)

                VStack(spacing: 6) {
                    StatBar(title: "Tempo", value: selectedCar.speedRating)
                    StatBar(title: "Beschleunigung", value: selectedCar.accelerationRating)
                    StatBar(title: "Kurven", value: selectedCar.handlingRating)
                    StatBar(title: "Gelände", value: selectedCar.offroadRating)
                }
            }
            .foregroundStyle(.white)
        }
    }

    private func arrowButton(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title.bold())
                .frame(width: 56, height: 56)
                .background(.ultraThinMaterial, in: .circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(12)
        .accessibilityLabel(label)
    }

    private func switchCar(by offset: Int) {
        let cars = CarSpec.all
        guard let index = cars.firstIndex(of: selectedCar) else { return }
        selectedCar = cars[(index + offset + cars.count) % cars.count]
    }

    // MARK: - Track

    private var trackSelection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Strecke")
                    .font(.title2.bold())
                Spacer()
                CoinLabel(amount: progress.coins)
                    .font(.title3.bold())
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.35), in: .capsule)
            }
            .foregroundStyle(.white)

            ForEach(TrackSpec.all) { track in
                Button {
                    selectedTrack = track
                } label: {
                    TrackCard(track: track, isSelected: track == selectedTrack, isLocked: !progress.isUnlocked(track))
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)

            steeringPicker
            actionButton
        }
    }

    /// Lets the player choose between arrows, steering wheel and tilting.
    private var steeringPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Lenkung")
                .font(.headline)
                .foregroundStyle(.white)
            HStack(spacing: 8) {
                ForEach(SteeringMode.allCases) { mode in
                    let isSelected = mode == steeringMode
                    Button {
                        steeringMode = mode
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: mode.systemImage)
                                .font(.title3)
                            Text(mode.title)
                                .font(.caption.bold())
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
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
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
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
                .font(.title2.bold())
                if !canAfford {
                    Text("Noch \(price - progress.coins) Münzen sammeln")
                        .font(.caption.bold())
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, canAfford ? 16 : 9)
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

    var body: some View {
        HStack {
            Text(title)
                .font(.caption.bold())
                .frame(width: 110, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.15))
                    Capsule()
                        .fill(LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing))
                        .frame(width: proxy.size.width * min(max(value, 0.05), 1))
                }
            }
            .frame(height: 8)
        }
        .animation(.spring(duration: 0.4), value: value)
    }
}

private struct TrackCard: View {
    let track: TrackSpec
    let isSelected: Bool
    let isLocked: Bool

    var body: some View {
        HStack(spacing: 14) {
            TrackMapView(track: track)
                .frame(width: 70, height: 70)
                .padding(6)
                .background(.black.opacity(0.25), in: .rect(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 3) {
                Text(track.name)
                    .font(.headline)
                Text(track.tagline)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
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
        .padding(10)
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
