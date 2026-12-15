//
//  GameHubView.swift
//  fabis-games
//

import SwiftUI

/// The games in the collection.
enum GameKind: String, CaseIterable, Identifiable {
    case rally
    case offroad
    case flight
    case fencing
    case snowboard
    case pizza
    case island
    case crash

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rally: "Rallye"
        case .offroad: "Offroad"
        case .flight: "Stuntflug"
        case .fencing: "Fechten"
        case .snowboard: "Snowboard"
        case .pizza: "Pizzaladen"
        case .island: "Insel"
        case .crash: "Crashtest"
        }
    }

    var subtitle: String {
        switch self {
        case .rally: "3 Autos · 3 Strecken"
        case .offroad: "3 Autos · 3 Gelände"
        case .flight: "3 Flugzeuge · 3 Parcours"
        case .fencing: "Sieg: +100 Münzen"
        case .snowboard: "+10 Münzen pro Rampe"
        case .pizza: "+10 Münzen pro Pizza"
        case .island: "Immer weiter übers Meer"
        case .crash: "Alle 6 Autos"
        }
    }

    var description: String {
        switch self {
        case .rally: "Drifte über Schotter, Sand und Schnee"
        case .offroad: "Kletter auf Gipfel, Klippen und Dünen"
        case .flight: "Sammle Münzen und zeig deine Stunts"
        case .fencing: "Schubs den Gegner von der Plattform"
        case .snowboard: "Rase den Berg hinunter und spring über Rampen"
        case .pizza: "Bring die Pizzen vom Ofen zu den Kunden"
        case .island: "Fäll Bäume und bau ein Boot zur nächsten Insel"
        case .crash: "Stell Hindernisse auf und rase gegen die Wand"
        }
    }

    var systemImage: String {
        switch self {
        case .rally: "car.side.fill"
        case .offroad: "mountain.2.fill"
        case .flight: "airplane"
        case .fencing: "figure.fencing"
        case .snowboard: "figure.snowboarding"
        case .pizza: "fork.knife"
        case .island: "sailboat.fill"
        case .crash: "car.side.rear.and.collision.and.car.side.front"
        }
    }

    var colors: [Color] {
        switch self {
        case .rally: [Color(red: 0.95, green: 0.45, blue: 0.1), Color(red: 0.75, green: 0.1, blue: 0.1)]
        case .offroad: [Color(red: 0.35, green: 0.7, blue: 0.25), Color(red: 0.15, green: 0.4, blue: 0.15)]
        case .flight: [Color(red: 0.2, green: 0.6, blue: 0.95), Color(red: 0.15, green: 0.2, blue: 0.7)]
        case .fencing: [Color(red: 0.6, green: 0.2, blue: 0.75), Color(red: 0.3, green: 0.1, blue: 0.45)]
        case .snowboard: [Color(red: 0.3, green: 0.75, blue: 0.85), Color(red: 0.1, green: 0.4, blue: 0.6)]
        case .pizza: [Color(red: 0.95, green: 0.7, blue: 0.15), Color(red: 0.8, green: 0.25, blue: 0.1)]
        case .island: [Color(red: 0.1, green: 0.7, blue: 0.65), Color(red: 0.05, green: 0.35, blue: 0.5)]
        case .crash: [Color(red: 0.95, green: 0.8, blue: 0.1), Color(red: 0.35, green: 0.35, blue: 0.38)]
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

                // Up to four games in two columns, up to six in three, more in four.
                let spacing: CGFloat = isCompact ? 12 : 22
                let count = GameKind.allCases.count
                let columns = count > 6 ? 4 : (count > 4 ? 3 : 2)
                Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
                    ForEach(Array(stride(from: 0, to: GameKind.allCases.count, by: columns)), id: \.self) { start in
                        GridRow {
                            ForEach(GameKind.allCases[start..<min(start + columns, GameKind.allCases.count)]) { game in
                                Button {
                                    onSelect(game)
                                } label: {
                                    GameCard(game: game, isCompact: isCompact, isNarrow: columns > 2)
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
    /// In narrow cards the symbol sits above the text.
    var isNarrow = false

    var body: some View {
        Group {
            if isNarrow {
                VStack(spacing: isCompact ? 4 : 10) {
                    Image(systemName: game.systemImage)
                        .font(.system(size: isCompact ? 34 : 70, weight: .bold))
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 6)
                    Text(game.title)
                        .font(.system(size: isCompact ? 20 : 32, weight: .black, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(game.description)
                        .font(isCompact ? .caption2 : .subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Text(game.subtitle)
                        .font(.caption2.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.25), in: .capsule)
                }
                .padding(isCompact ? 8 : 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                wideContent
            }
        }
        .foregroundStyle(.white)
        .background(LinearGradient(colors: game.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: isCompact ? 20 : 30))
        .overlay(RoundedRectangle(cornerRadius: isCompact ? 20 : 30).strokeBorder(.white.opacity(0.35), lineWidth: 2))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var wideContent: some View {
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
        .padding(isCompact ? 12 : 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview(traits: .landscapeLeft) {
    GameHubView(progress: PlayerProgress()) { _ in }
}
