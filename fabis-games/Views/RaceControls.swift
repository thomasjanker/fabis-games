//
//  RaceControls.swift
//  fabis-games
//
//  On-screen steering buttons, pedals and the speedometer.
//

import SwiftUI

/// A game that is driven with the steering controls and pedals.
protocol DriverInputReceiver: AnyObject {
    var input: DriverInput { get set }
    /// Position of the cruise control slider, 0 (off) … 1 (top speed).
    var cruiseLevel: Float { get set }
    var topSpeedKmh: Float { get }
}

extension RaceGame: DriverInputReceiver {
    var topSpeedKmh: Float { car.topSpeedKmh }
}

/// A control that reports when a finger touches it and when it lets go.
/// Several of them can be held at the same time (e.g. gas and steering).
struct HoldButton<Content: View>: View {
    let onChange: (Bool) -> Void
    @ViewBuilder let content: (Bool) -> Content

    @State private var isPressed = false

    var body: some View {
        content(isPressed)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isPressed else { return }
                        isPressed = true
                        onChange(true)
                    }
                    .onEnded { _ in
                        isPressed = false
                        onChange(false)
                    }
            )
            .scaleEffect(isPressed ? 0.93 : 1)
            .animation(.easeOut(duration: 0.08), value: isPressed)
    }
}

struct SteeringControls: View {
    let game: any DriverInputReceiver
    var scale: CGFloat = 1

    var body: some View {
        HStack(spacing: 18) {
            steeringButton("chevron.left", label: "Links lenken") { game.input.steerLeft = $0 }
            steeringButton("chevron.right", label: "Rechts lenken") { game.input.steerRight = $0 }
        }
    }

    private func steeringButton(_ systemImage: String, label: String, onChange: @escaping (Bool) -> Void) -> some View {
        HoldButton(onChange: onChange) { pressed in
            Image(systemName: systemImage)
                .font(.system(size: 44 * scale, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 110 * scale, height: 110 * scale)
                .background(.black.opacity(pressed ? 0.6 : 0.35), in: .circle)
                .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 3))
        }
        .accessibilityLabel(label)
    }
}

/// A steering wheel on the touch screen: drag around it to steer, let go and it springs back.
struct SteeringWheelControl: View {
    let game: any DriverInputReceiver
    var size: CGFloat = 190

    /// Wheel rotation in degrees; clockwise steers right.
    @State private var rotation: Double = 0
    @State private var lastAngle: Double?
    private let maxRotation: Double = 120

    var body: some View {
        SteeringWheelGraphic()
            .rotationEffect(.degrees(rotation))
            .frame(width: size, height: size)
            .contentShape(.circle)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let dx = value.location.x - size / 2
                        let dy = value.location.y - size / 2
                        // Directly in the centre the angle jumps around, so ignore it there.
                        guard dx * dx + dy * dy > 18 * 18 else { return }
                        let angle = atan2(dy, dx) * 180 / .pi
                        if let lastAngle {
                            var delta = angle - lastAngle
                            if delta > 180 { delta -= 360 } else if delta < -180 { delta += 360 }
                            rotation = min(max(rotation + delta, -maxRotation), maxRotation)
                        }
                        lastAngle = angle
                        game.input.analogSteering = Float(rotation / maxRotation)
                    }
                    .onEnded { _ in
                        lastAngle = nil
                        game.input.analogSteering = 0
                        withAnimation(.spring(duration: 0.35)) { rotation = 0 }
                    }
            )
            .accessibilityElement()
            .accessibilityLabel("Lenkrad")
            .accessibilityValue(rotation == 0 ? "Gerade" : rotation > 0 ? "Rechts" : "Links")
    }
}

/// A three-spoke rally steering wheel with a red top marker.
private struct SteeringWheelGraphic: View {
    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let rim = size * 0.12
            ZStack {
                Circle()
                    .fill(.black.opacity(0.25))

                // Spokes: left, right and bottom.
                ForEach([90.0, 270.0, 180.0], id: \.self) { angle in
                    Capsule()
                        .fill(LinearGradient(colors: [Color(white: 0.45), Color(white: 0.2)], startPoint: .top, endPoint: .bottom))
                        .frame(width: size * 0.13, height: size * 0.42)
                        .offset(y: -size * 0.2)
                        .rotationEffect(.degrees(angle))
                }

                // Rim with a little grip texture.
                Circle()
                    .strokeBorder(
                        AngularGradient(colors: [Color(white: 0.25), Color(white: 0.1), Color(white: 0.25), Color(white: 0.1), Color(white: 0.25)],
                                        center: .center),
                        lineWidth: rim
                    )
                Circle()
                    .strokeBorder(.white.opacity(0.25), lineWidth: 1.5)
                    .padding(rim * 0.15)

                // Red 12 o'clock marker, typical for rally wheels.
                Capsule()
                    .fill(.red)
                    .frame(width: size * 0.06, height: rim * 1.05)
                    .offset(y: -size / 2 + rim / 2)

                // Hub.
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.4), Color(white: 0.12)], center: .topLeading, startRadius: 0, endRadius: size * 0.25))
                    .frame(width: size * 0.32)
                Image(systemName: "flag.checkered")
                    .font(.system(size: size * 0.11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .frame(width: size, height: size)
        }
    }
}

/// Shown instead of steering controls when steering by tilting the device.
struct TiltHint: View {
    var body: some View {
        Label("Gerät neigen zum Lenken", systemImage: "iphone.landscape")
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.black.opacity(0.45), in: .capsule)
            .padding(.bottom, 8)
    }
}

/// Makes the car hop, e.g. over an animal. Available after buying the jump.
struct JumpButton: View {
    var scale: CGFloat = 1
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: "arrow.up.forward.circle.fill")
                    .font(.system(size: 30 * scale, weight: .heavy))
                Text("SPRUNG")
                    .font(.system(size: 13 * scale, weight: .black, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(width: 88 * scale, height: 88 * scale)
            .background(Color.orange.opacity(0.75), in: .circle)
            .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Springen")
    }
}

struct PedalControls: View {
    let game: any DriverInputReceiver
    var scale: CGFloat = 1

    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            CruiseSlider(game: game, scale: scale)
            HoldButton(onChange: { pressed in
                game.input.brake = pressed
                // Braking switches the cruise control off.
                if pressed { game.cruiseLevel = 0 }
            }) { pressed in
                pedal(title: "BREMSE", systemImage: "arrow.down", color: .red, pressed: pressed)
                    .frame(width: 92 * scale, height: 110 * scale)
            }
            .accessibilityLabel("Bremse")

            HoldButton(onChange: { game.input.throttle = $0 }) { pressed in
                pedal(title: "GAS", systemImage: "arrow.up", color: .green, pressed: pressed)
                    .frame(width: 100 * scale, height: 160 * scale)
            }
            .accessibilityLabel("Gas")
        }
    }

    private func pedal(title: String, systemImage: String, color: Color, pressed: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 30, weight: .heavy))
            Text(title)
                .font(.system(size: 15, weight: .black, design: .rounded))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(color.opacity(pressed ? 0.85 : 0.5), in: .rect(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.6), lineWidth: 3))
    }
}

/// Cruise control: slide it up and the car keeps that speed by itself.
struct CruiseSlider: View {
    let game: any DriverInputReceiver
    var scale: CGFloat = 1

    var body: some View {
        let level = CGFloat(game.cruiseLevel)
        let kmh = Int((game.cruiseLevel * game.topSpeedKmh).rounded())
        VStack(spacing: 4 * scale) {
            Text(level > 0 ? "\(kmh)" : "AUS")
                .font(.system(size: 15 * scale, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(level > 0 ? .cyan : .white.opacity(0.7))
            GeometryReader { proxy in
                let height = proxy.size.height
                let thumb = 30 * scale
                ZStack(alignment: .bottom) {
                    Capsule().fill(.black.opacity(0.4))
                    Capsule()
                        .fill(LinearGradient(colors: [.cyan, .blue], startPoint: .top, endPoint: .bottom))
                        .frame(height: thumb + level * (height - thumb))
                        .opacity(level > 0 ? 0.85 : 0)
                    RoundedRectangle(cornerRadius: 8 * scale)
                        .fill(.white)
                        .overlay {
                            VStack(spacing: 3 * scale) {
                                ForEach(0..<3, id: \.self) { _ in
                                    Capsule().fill(.gray).frame(width: 22 * scale, height: 2 * scale)
                                }
                            }
                        }
                        .frame(height: thumb)
                        .padding(.horizontal, 4 * scale)
                        .offset(y: -level * (height - thumb))
                        .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
                }
                .overlay(Capsule().strokeBorder(.white.opacity(0.6), lineWidth: 3))
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let fraction = 1 - (value.location.y - thumb / 2) / (height - thumb)
                            let clamped = Float(min(max(fraction, 0), 1))
                            // Snap to "off" near the bottom.
                            game.cruiseLevel = clamped < 0.06 ? 0 : clamped
                        }
                )
            }
            Text("TEMPO")
                .font(.system(size: 12 * scale, weight: .black, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: 58 * scale, height: 160 * scale)
        .accessibilityElement()
        .accessibilityLabel("Fahrtregler")
        .accessibilityValue(level > 0 ? "\(kmh) Kilometer pro Stunde" : "Aus")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: game.cruiseLevel = min(game.cruiseLevel + 0.1, 1)
            case .decrement: game.cruiseLevel = game.cruiseLevel <= 0.1 ? 0 : game.cruiseLevel - 0.1
            @unknown default: break
            }
        }
    }
}

/// Round gauge from 0 to 200 km/h with needle and digital readout.
struct Speedometer: View {
    let speed: Int
    var maxSpeed = 200

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let fraction = min(Double(speed) / Double(maxSpeed), 1)
            let ring = size * 0.08

            ZStack {
                Circle().fill(.black.opacity(0.55))
                Circle().strokeBorder(.white.opacity(0.3), lineWidth: 2)

                // Background arc and coloured speed arc (270° open at the bottom).
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(.white.opacity(0.18), style: StrokeStyle(lineWidth: ring, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .padding(size * 0.1)
                Circle()
                    .trim(from: 0, to: 0.75 * fraction)
                    .stroke(
                        AngularGradient(colors: [.green, .yellow, .orange, .red], center: .center,
                                        startAngle: .degrees(0), endAngle: .degrees(270)),
                        style: StrokeStyle(lineWidth: ring, lineCap: .round)
                    )
                    .rotationEffect(.degrees(135))
                    .padding(size * 0.1)

                // Scale numbers.
                ForEach(0...5, id: \.self) { step in
                    let angle = Angle.degrees(-135 + 270 * Double(step) / 5)
                    let radius = size * 0.26
                    Text("\(step * maxSpeed / 5)")
                        .font(.system(size: size * 0.07, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.8))
                        .offset(x: radius * sin(angle.radians), y: -radius * cos(angle.radians))
                }

                // Needle.
                Capsule()
                    .fill(.red)
                    .frame(width: size * 0.025, height: size * 0.36)
                    .offset(y: -size * 0.16)
                    .rotationEffect(.degrees(-135 + 270 * fraction))
                    .shadow(radius: 2)
                Circle()
                    .fill(.white)
                    .frame(width: size * 0.07)

                VStack(spacing: -2) {
                    Text("\(speed)")
                        .font(.system(size: size * 0.16, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("km/h")
                        .font(.system(size: size * 0.07, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .foregroundStyle(.white)
                // Sits in the open gap at the bottom of the scale, below the "0" and "200" labels.
                .offset(y: size * 0.33)
            }
            .frame(width: size, height: size)
            .animation(.linear(duration: 0.1), value: speed)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Geschwindigkeit")
        .accessibilityValue("\(speed) Kilometer pro Stunde")
    }
}

#Preview {
    Speedometer(speed: 96)
        .frame(width: 200, height: 200)
        .padding()
        .background(.gray)
}
