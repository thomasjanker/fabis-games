//
//  GameHubView.swift
//  fabis-games
//

import SwiftUI

/// The games in the collection.
enum GameKind: String, CaseIterable, Identifiable {
    case rally
    case flight
    case fencing
    case snowboard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rally: "Rallye"
        case .flight: "Stuntflug"
        case .fencing: "Fechten"
        case .snowboard: "Snowboard"
        }
    }

    var subtitle: String {
        switch self {
        case .rally: "3 Autos · 3 Strecken"
        case .flight: "3 Flugzeuge · 3 Parcours"
        case .fencing: "Sieg: +100 Münzen"
        case .snowboard: "+10 Münzen pro Rampe"
        }
    }

    var description: String {
        switch self {
        case .rally: "Drifte über Schotter, Sand und Schnee"
        case .flight: "Sammle Münzen und zeig deine Stunts"
        case .fencing: "Schubs den Gegner von der Plattform"
        case .snowboard: "Rase den Berg hinunter und spring über Rampen"
        }
    }

    var systemImage: String {
        switch self {
        case .rally: "car.side.fill"
        case .flight: "airplane"
        case .fencing: "figure.fencing"
        case .snowboard: "figure.snowboarding"
        }
    }

    var colors: [Color] {
        switch self {
        case .rally: [Color(red: 0.95, green: 0.45, blue: 0.1), Color(red: 0.75, green: 0.1, blue: 0.1)]
        case .flight: [Color(red: 0.2, green: 0.6, blue: 0.95), Color(red: 0.15, green: 0.2, blue: 0.7)]
        case .fencing: [Color(red: 0.6, green: 0.2, blue: 0.75), Color(red: 0.3, green: 0.1, blue: 0.45)]
        case .snowboard: [Color(red: 0.3, green: 0.75, blue: 0.85), Color(red: 0.1, green: 0.4, blue: 0.6)]
        }
    }
}

/// Start screen of the collection: pick a game. The coins are shared by all games.
struct GameHubView: View {
    let progress: PlayerProgress
    let onSelect: (GameKind) -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.07, green: 0.08, blue: 0.14), Color(red: 0.16, green: 0.1, blue: 0.2)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: isCompact ? 12 : 28) {
                HStack {
                    Text("FABIS SPIELE")
                        .font(.system(size: isCompact ? 30 : 48, weight: .black, design: .rounded))
                        .italic()
                        .foregroundStyle(LinearGradient(colors: [.yellow, .orange, .pink], startPoint: .leading, endPoint: .trailing))
                    Spacer()
                    WalletBadge(coins: progress.coins, isCompact: isCompact)
                }

                // Two columns: with four games this gives a 2 × 2 grid.
                let spacing: CGFloat = isCompact ? 12 : 22
                Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
                    ForEach(Array(stride(from: 0, to: GameKind.allCases.count, by: 2)), id: \.self) { start in
                        GridRow {
                            ForEach(GameKind.allCases[start..<min(start + 2, GameKind.allCases.count)]) { game in
                                Button {
                                    onSelect(game)
                                } label: {
                                    GameCard(game: game, isCompact: isCompact)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Text("Münzen aus allen Spielen landen in einer Spardose.")
                    .font(isCompact ? .caption : .subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(isCompact ? 16 : 32)
        }
    }
}

private struct GameCard: View {
    let game: GameKind
    let isCompact: Bool

    var body: some View {
        HStack(spacing: isCompact ? 12 : 22) {
            Image(systemName: game.systemImage)
                .font(.system(size: isCompact ? 44 : 80, weight: .bold))
                .frame(width: isCompact ? 64 : 120)
                .shadow(color: .black.opacity(0.3), radius: 8, y: 6)
            VStack(alignment: .leading, spacing: isCompact ? 3 : 8) {
                Text(game.title)
                    .font(.system(size: isCompact ? 22 : 34, weight: .black, design: .rounded))
                Text(game.description)
                    .font(isCompact ? .caption : .headline)
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                Text(game.subtitle)
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.25), in: .capsule)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(isCompact ? 12 : 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: game.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: isCompact ? 20 : 30))
        .overlay(RoundedRectangle(cornerRadius: isCompact ? 20 : 30).strokeBorder(.white.opacity(0.35), lineWidth: 2))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

#Preview(traits: .landscapeLeft) {
    GameHubView(progress: PlayerProgress()) { _ in }
}
