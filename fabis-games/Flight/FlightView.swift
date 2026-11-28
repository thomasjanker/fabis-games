//
//  FlightView.swift
//  fabis-games
//

import RealityKit
import SwiftUI

/// How the plane is steered.
enum FlightSteeringMode: String, CaseIterable, Identifiable {
    case tilt
    case joystick

    static let storageKey = "flightSteeringMode"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tilt: "Neigen"
        case .joystick: "Joystick"
        }
    }

    var systemImage: String {
        switch self {
        case .tilt: "iphone.landscape"
        case .joystick: "gamecontroller"
        }
    }
}

/// The 3D flight with HUD, steering and stunt buttons on top.
struct FlightView: View {
    let onExit: () -> Void
    @State private var game: FlightGame
    @State private var tilt = TiltSteering()
    @AppStorage(FlightSteeringMode.storageKey) private var steeringMode: FlightSteeringMode = .tilt

    init(plane: PlaneSpec, course: FlightCourseSpec, progress: PlayerProgress, onExit: @escaping () -> Void) {
        self.onExit = onExit
        let withObstacles = UserDefaults.standard.string(forKey: ObstacleSetting.flightKey) != ObstacleSetting.off.rawValue
        let hasBoosters = progress.isUnlocked(item: FlightGame.boostItemID, price: FlightGame.boostPrice)
        let game = FlightGame(plane: plane, course: course, withObstacles: withObstacles, hasBoosters: hasBoosters)
        game.onCoins = { progress.addCoins($0) }
        game.onPenalty = { progress.removeCoins($0) }
        _game = State(initialValue: game)
    }

    var body: some View {
        ZStack {
            RealityView { content in
                content.camera = .virtual
                if let environment = try? await ProceduralTextures.environment(for: game.course.theme) {
                    content.environment = .skybox(environment)
                }
                await game.buildScene(in: content)
            }
            .ignoresSafeArea()

            if game.phase == .loading {
                ZStack {
                    Color.black.ignoresSafeArea()
                    VStack(spacing: 16) {
                        ProgressView().controlSize(.large).tint(.white)
                        Text("\(game.course.name) wird aufgebaut …")
                            .font(.title3.bold())
                            .foregroundStyle(.white)
                    }
                }
            } else {
                FlightHUD(game: game, steeringMode: steeringMode, onRestart: restart, onExit: onExit)
            }
        }
        .background(.black)
        .onAppear {
            if steeringMode == .tilt {
                tilt.start()
                game.inputProvider = { [tilt] in
                    guard let turn = tilt.steering, let pitch = tilt.pitch else { return nil }
                    return FlightInput(turn: turn, pitch: pitch)
                }
            }
        }
        .onDisappear {
            game.stop()
            tilt.stop()
        }
    }

    private func restart() {
        tilt.calibrate()
        game.restart()
    }
}

private struct FlightHUD: View {
    let game: FlightGame
    let steeringMode: FlightSteeringMode
    let onRestart: () -> Void
    let onExit: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        ZStack {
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

                    FlightStatusPanel(game: game)
                    Spacer()
                    TooLowBadge(game: game)
                }
                Spacer()
                HStack(alignment: .bottom) {
                    switch steeringMode {
                    case .joystick:
                        JoystickControl(size: isCompact ? 150 : 190) { game.input = $0 }
                    case .tilt:
                        TiltHint()
                    }
                    Spacer()
                    if game.hasBoosters {
                        BoostButton(game: game, scale: isCompact ? 0.8 : 1)
                    }
                    StuntButtons(game: game, scale: isCompact ? 0.8 : 1)
                }
            }
            .padding(.horizontal, isCompact ? 16 : 28)
            .padding(.vertical, isCompact ? 10 : 20)

            StuntPromptView(game: game)
            FlightBannerView(game: game)
            FlightCountdown(game: game)

            if game.phase == .finished {
                FlightResultView(game: game, onRestart: onRestart, onExit: onExit)
                    .scaleEffect(isCompact ? 0.8 : 1)
            }
        }
    }
}

// MARK: - HUD parts

private struct FlightStatusPanel: View {
    let game: FlightGame

    var body: some View {
        HStack(spacing: 18) {
            stat("STUNTS", "\(game.stuntsDone)/\(game.stuntsTotal)")
            stat("ZEIT", RaceGame.format(game.displayTime))
            VStack(alignment: .leading, spacing: 0) {
                Text("MÜNZEN")
                    .font(.caption2.bold())
                    .foregroundStyle(.white.opacity(0.7))
                CoinLabel(amount: game.coinsEarned)
                    .font(.title2.bold())
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(.black.opacity(0.45), in: .rect(cornerRadius: 14))
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.caption2.bold())
                .foregroundStyle(.white.opacity(0.7))
            Text(value)
                .font(.title2.bold())
                .monospacedDigit()
        }
    }
}

private struct TooLowBadge: View {
    let game: FlightGame

    var body: some View {
        if game.isTooLow && game.phase == .flying {
            Label("Zu tief!", systemImage: "arrow.up.circle.fill")
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.orange.opacity(0.85), in: .capsule)
        }
    }
}

/// Big, pulsing request to fly a stunt now.
private struct StuntPromptView: View {
    let game: FlightGame
    @State private var pulse = false

    var body: some View {
        VStack {
            if let stunt = game.stuntPrompt, game.activeStunt == nil {
                Label("Jetzt \(stunt.title.uppercased())!", systemImage: stunt.systemImage)
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color(stunt.color).opacity(0.9), in: .capsule)
                    .scaleEffect(pulse ? 1.08 : 1)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { pulse = true }
                    }
                    .onDisappear { pulse = false }
                    .padding(.top, 80)
            }
            Spacer()
        }
        .allowsHitTesting(false)
    }
}

private struct FlightBannerView: View {
    let game: FlightGame

    var body: some View {
        VStack {
            Spacer()
            if let banner = game.banner {
                Text(banner.text)
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .background(banner.kind == .good ? Color.green.opacity(0.85) : Color.red.opacity(0.8), in: .capsule)
                    .id(banner.id)
                    .transition(.scale.combined(with: .opacity))
            }
            Spacer()
            Spacer()
        }
        .animation(.spring(duration: 0.3), value: game.banner)
        .allowsHitTesting(false)
    }
}

private struct FlightCountdown: View {
    let game: FlightGame

    var body: some View {
        Group {
            if case .countdown(let value) = game.phase {
                Text("\(value)")
                    .font(.system(size: 120, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 10)
                    .id(value)
                    .transition(.scale.combined(with: .opacity))
            } else if game.phase == .flying && game.displayTime < 1 {
                Text("LOS!")
                    .font(.system(size: 120, weight: .black, design: .rounded))
                    .foregroundStyle(.green)
                    .shadow(color: .black.opacity(0.6), radius: 10)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct FlightResultView: View {
    let game: FlightGame
    let onRestart: () -> Void
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "airplane")
                .font(.system(size: 44))
            Text("Geschafft!")
                .font(.system(size: 44, weight: .black, design: .rounded))
            CoinLabel(amount: game.coinsEarned, prefix: "+")
                .font(.title.bold())

            VStack(spacing: 4) {
                row("Münzen", "\(game.coinsCollected) von \(game.coinsTotal)")
                row("Stunts", "\(game.stuntsDone) von \(game.stuntsTotal)")
                row("Zusammenstöße", "\(game.obstaclesHit)")
                row("Flugzeit", RaceGame.format(game.displayTime))
            }
            .font(.title3)
            .frame(width: 260)

            HStack(spacing: 14) {
                Button(action: onRestart) {
                    Label("Nochmal", systemImage: "arrow.counterclockwise")
                        .frame(minWidth: 130)
                        .padding(.vertical, 12)
                        .background(.orange, in: .rect(cornerRadius: 14))
                }
                Button(action: onExit) {
                    Label("Menü", systemImage: "house.fill")
                        .frame(minWidth: 130)
                        .padding(.vertical, 12)
                        .background(.white.opacity(0.2), in: .rect(cornerRadius: 14))
                }
            }
            .buttonStyle(.plain)
            .font(.headline)
        }
        .foregroundStyle(.white)
        .padding(28)
        .background(.black.opacity(0.7), in: .rect(cornerRadius: 28))
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).bold().monospacedDigit()
        }
    }
}

// MARK: - Controls

/// Fires the booster nozzles; the ring shows how far they have recharged.
private struct BoostButton: View {
    let game: FlightGame
    var scale: CGFloat = 1

    var body: some View {
        let ready = game.boostCharge >= 1 && !game.isBoosting
        Button {
            game.boost()
        } label: {
            ZStack {
                Circle()
                    .fill(game.isBoosting ? Color.orange : Color.red.opacity(ready ? 0.85 : 0.4))
                Circle()
                    .trim(from: 0, to: CGFloat(game.isBoosting ? 1 : game.boostCharge))
                    .stroke(.white, style: StrokeStyle(lineWidth: 5 * scale, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(4 * scale)
                VStack(spacing: 2) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 30 * scale, weight: .heavy))
                    Text("TURBO")
                        .font(.system(size: 13 * scale, weight: .black, design: .rounded))
                }
                .foregroundStyle(.white)
            }
            .frame(width: 100 * scale, height: 100 * scale)
            .scaleEffect(game.isBoosting ? 1.08 : 1)
            .animation(.spring(duration: 0.3), value: game.isBoosting)
        }
        .buttonStyle(.plain)
        .disabled(!ready || game.phase != .flying)
        .accessibilityLabel("Turbo")
        .accessibilityValue(ready ? "Bereit" : "Lädt")
    }
}

/// The stunt buttons. The requested stunt lights up.
private struct StuntButtons: View {
    let game: FlightGame
    var scale: CGFloat = 1

    var body: some View {
        HStack(spacing: 10 * scale) {
            ForEach(StuntKind.allCases, id: \.self) { stunt in
                button(stunt)
            }
        }
    }

    private func button(_ stunt: StuntKind) -> some View {
        let isRequested = game.stuntPrompt == stunt && game.activeStunt == nil
        return Button {
            game.perform(stunt)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: stunt.systemImage)
                    .font(.system(size: 32 * scale, weight: .heavy))
                Text(stunt.title.uppercased())
                    .font(.system(size: 13 * scale, weight: .black, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
            .frame(width: 100 * scale, height: 100 * scale)
            .background(Color(stunt.color).opacity(isRequested ? 0.95 : 0.5), in: .rect(cornerRadius: 24 * scale))
            .overlay(
                RoundedRectangle(cornerRadius: 24 * scale)
                    .strokeBorder(.white.opacity(isRequested ? 1 : 0.6), lineWidth: isRequested ? 5 : 3)
            )
            .scaleEffect(isRequested ? 1.08 : 1)
            .animation(.spring(duration: 0.3), value: isRequested)
        }
        .buttonStyle(.plain)
        .disabled(game.activeStunt != nil || game.phase != .flying)
        .accessibilityLabel(stunt.title)
    }
}

/// A round touch joystick: drag the knob to steer and climb or dive.
struct JoystickControl: View {
    var size: CGFloat = 190
    let onChange: (FlightInput) -> Void

    @State private var knob: CGSize = .zero

    var body: some View {
        let radius = size / 2
        let knobSize = size * 0.38
        ZStack {
            Circle().fill(.black.opacity(0.3))
            Circle().strokeBorder(.white.opacity(0.6), lineWidth: 3)
            // Direction hints.
            ForEach(["chevron.up", "chevron.down", "chevron.left", "chevron.right"], id: \.self) { symbol in
                Image(systemName: symbol)
                    .font(.system(size: size * 0.1, weight: .bold))
                    .foregroundStyle(.white.opacity(0.5))
                    .offset(offset(for: symbol, distance: radius * 0.75))
            }
            Circle()
                .fill(RadialGradient(colors: [Color(white: 0.9), Color(white: 0.5)], center: .topLeading, startRadius: 0, endRadius: knobSize))
                .frame(width: knobSize, height: knobSize)
                .shadow(radius: 4)
                .offset(knob)
        }
        .frame(width: size, height: size)
        .contentShape(.circle)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    var dx = value.location.x - radius
                    var dy = value.location.y - radius
                    let maxDistance = radius - knobSize / 2
                    let distance = (dx * dx + dy * dy).squareRoot()
                    if distance > maxDistance {
                        dx *= maxDistance / distance
                        dy *= maxDistance / distance
                    }
                    knob = CGSize(width: dx, height: dy)
                    // Knob up = climb, down = dive (screen y grows downwards).
                    onChange(FlightInput(turn: Float(dx / maxDistance), pitch: Float(-dy / maxDistance)))
                }
                .onEnded { _ in
                    withAnimation(.spring(duration: 0.3)) { knob = .zero }
                    onChange(FlightInput())
                }
        )
        .accessibilityElement()
        .accessibilityLabel("Joystick")
    }

    private func offset(for symbol: String, distance: CGFloat) -> CGSize {
        switch symbol {
        case "chevron.up": CGSize(width: 0, height: -distance)
        case "chevron.down": CGSize(width: 0, height: distance)
        case "chevron.left": CGSize(width: -distance, height: 0)
        default: CGSize(width: distance, height: 0)
        }
    }
}
