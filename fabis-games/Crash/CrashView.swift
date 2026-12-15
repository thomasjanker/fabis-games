//
//  CrashView.swift
//  fabis-games
//

import RealityKit
import SwiftUI

/// The crash test: place obstacles, drive, look at the damage.
struct CrashView: View {
    let onExit: () -> Void
    @State private var game: CrashGame

    init(car: CarSpec, progress: PlayerProgress, onExit: @escaping () -> Void) {
        self.onExit = onExit
        let game = CrashGame(car: car)
        game.onCoins = { progress.addCoins($0) }
        _game = State(initialValue: game)
    }

    var body: some View {
        ZStack {
            RealityView { content in
                content.camera = .virtual
                if let environment = try? await ProceduralTextures.environment(for: .forest) {
                    content.environment = .skybox(environment)
                }
                await game.buildScene(in: content)
            }
            .ignoresSafeArea()

            switch game.phase {
            case .loading:
                ZStack {
                    Color.black.ignoresSafeArea()
                    VStack(spacing: 16) {
                        ProgressView().controlSize(.large).tint(.white)
                        Text("Die Teststrecke wird aufgebaut …").font(.title3.bold()).foregroundStyle(.white)
                    }
                }
            case .setup:
                CrashSetupOverlay(game: game, onExit: onExit)
            case .driving:
                CrashDrivingHUD(game: game, onExit: onExit)
            case .result:
                CrashResultView(game: game, onExit: onExit)
            }
        }
        .background(.black)
        .onDisappear { game.stop() }
    }
}

// MARK: - Placing obstacles

private struct CrashSetupOverlay: View {
    let game: CrashGame
    let onExit: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        VStack(spacing: isCompact ? 8 : 12) {
            HStack(spacing: 12) {
                Button(action: onExit) {
                    Image(systemName: "xmark")
                        .font(.title3.bold())
                        .frame(width: 48, height: 48)
                        .background(.ultraThinMaterial, in: .circle)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .accessibilityLabel("Zurück zum Menü")

                Text("Hindernisse aufstellen")
                    .font(isCompact ? .headline : .title2.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.45), in: .capsule)
                Spacer()
                smallButton("Zufall", systemImage: "dice.fill", action: game.randomize)
                smallButton("Leeren", systemImage: "trash.fill", action: game.clearObstacles)
            }

            Spacer()

            // Choose what to place.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CrashObstacleKind.allCases) { kind in
                        Button {
                            game.selectedKind = kind
                        } label: {
                            Label(kind.title, systemImage: kind.systemImage)
                                .font(isCompact ? .caption.bold() : .subheadline.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(kind.color.opacity(game.selectedKind == kind ? 0.95 : 0.35), in: .capsule)
                                .overlay(Capsule().strokeBorder(.white, lineWidth: game.selectedKind == kind ? 2 : 0))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(game.selectedKind == kind ? .isSelected : [])
                    }
                }
            }

            HStack(alignment: .center, spacing: 12) {
                RunwayEditor(game: game)
                    .frame(height: isCompact ? 92 : 130)
                Button(action: game.start) {
                    VStack(spacing: 4) {
                        Image(systemName: "flag.checkered")
                            .font(.system(size: isCompact ? 26 : 34, weight: .heavy))
                        Text("LOS!")
                            .font(.system(size: isCompact ? 16 : 20, weight: .black, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .frame(width: isCompact ? 90 : 120, height: isCompact ? 92 : 130)
                    .background(LinearGradient(colors: [.orange, .red], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Crashtest starten")
            }
            Text("Tippe auf die Bahn, um das Hindernis aufzustellen. Tippe auf ein Hindernis, um es wieder wegzunehmen.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(.horizontal, isCompact ? 16 : 28)
        .padding(.vertical, isCompact ? 10 : 20)
    }

    private func smallButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.black.opacity(0.5), in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

/// The runway seen from above: start on the left, wall on the right.
private struct RunwayEditor: View {
    let game: CrashGame

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let length = CGFloat(CrashGame.runwayLength)
            let half = CGFloat(CrashGame.halfWidth)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.22))
                // Dashed middle line and distance marks.
                Path { path in
                    path.move(to: CGPoint(x: 0, y: height / 2))
                    path.addLine(to: CGPoint(x: width, y: height / 2))
                }
                .stroke(.white.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [8, 8]))
                ForEach([100, 200, 300, 400, 500], id: \.self) { meters in
                    Text("\(600 - meters) m")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                        .position(x: CGFloat(meters) / length * width, y: 8)
                }
                // Start and wall.
                Rectangle().fill(.green.opacity(0.8)).frame(width: 6, height: height)
                Rectangle()
                    .fill(LinearGradient(colors: [.yellow, .black, .yellow, .black], startPoint: .top, endPoint: .bottom))
                    .frame(width: 8, height: height)
                    .offset(x: width - 8)

                ForEach(game.layout) { obstacle in
                    Button {
                        game.remove(obstacle)
                    } label: {
                        Image(systemName: obstacle.kind.systemImage)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(obstacle.kind.color, in: .circle)
                            .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .position(x: CGFloat(obstacle.z) / length * width, y: (half - CGFloat(obstacle.x)) / (2 * half) * height)
                    .accessibilityLabel("\(obstacle.kind.title) entfernen")
                }
            }
            .contentShape(.rect)
            .onTapGesture { location in
                let z = Float(location.x / width * length)
                let x = Float(half - location.y / height * 2 * half)
                game.place(z: z, x: x)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.6), lineWidth: 2))
    }
}

// MARK: - Driving

private struct CrashDrivingHUD: View {
    let game: CrashGame
    let onExit: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        VStack {
            HStack(alignment: .top, spacing: 12) {
                Button(action: onExit) {
                    Image(systemName: "xmark")
                        .font(.title3.bold())
                        .frame(width: 48, height: 48)
                        .background(.ultraThinMaterial, in: .circle)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .accessibilityLabel("Zurück zum Menü")

                HStack(spacing: 18) {
                    stat("BIS ZUR WAND", "\(game.distanceToWall) m")
                    stat("SCHADEN", "\(game.damage) %")
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(.black.opacity(0.45), in: .rect(cornerRadius: 14))
                Spacer()
                if isCompact {
                    Speedometer(speed: game.speedKmh, maxSpeed: 200).frame(width: 100, height: 100)
                }
            }
            Spacer()
            HStack(alignment: .bottom) {
                Label("Lenken geht nicht – nur Gas und Bremse!", systemImage: "steeringwheel.slash")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.45), in: .capsule)
                Spacer()
                if !isCompact {
                    Speedometer(speed: game.speedKmh, maxSpeed: 200).frame(width: 160, height: 160)
                }
                PedalControls(game: game, scale: isCompact ? 0.78 : 1)
            }
        }
        .padding(.horizontal, isCompact ? 16 : 28)
        .padding(.vertical, isCompact ? 10 : 20)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption2.bold()).foregroundStyle(.white.opacity(0.7))
            Text(value).font(.title2.bold()).monospacedDigit()
        }
    }
}

// MARK: - Result

private struct CrashResultView: View {
    let game: CrashGame
    let onExit: () -> Void

    var body: some View {
        VStack {
            Spacer()
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Crash!")
                        .font(.system(size: 34, weight: .black, design: .rounded))
                    Label("Aufprall mit \(game.impactSpeedKmh) km/h", systemImage: "speedometer")
                    Label("Schaden: \(game.damage) %", systemImage: "car.side.rear.and.collision.and.car.side.front")
                    Label("Abgefallene Teile: \(game.partsLost)", systemImage: "gearshape.2.fill")
                    CoinLabel(amount: game.coinsEarned, prefix: "+").font(.title3.bold())
                }
                .font(.headline)
                VStack(spacing: 10) {
                    resultButton("Nochmal", systemImage: "arrow.counterclockwise", color: .orange, action: game.again)
                    resultButton("Hindernisse ändern", systemImage: "square.and.pencil", color: .blue, action: game.editObstacles)
                    resultButton("Menü", systemImage: "house.fill", color: .white.opacity(0.2), action: onExit)
                }
            }
            .foregroundStyle(.white)
            .padding(22)
            .background(.black.opacity(0.7), in: .rect(cornerRadius: 26))
            .padding(.bottom, 16)
        }
    }

    private func resultButton(_ title: String, systemImage: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .frame(minWidth: 210)
                .padding(.vertical, 10)
                .background(color, in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}
