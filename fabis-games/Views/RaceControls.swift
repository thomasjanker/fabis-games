//
//  RaceControls.swift
//  fabis-games
//
//  On-screen steering buttons, pedals and the speedometer.
//

import SwiftUI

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
    let game: RaceGame

    var body: some View {
        HStack(spacing: 18) {
            steeringButton("chevron.left", label: "Links lenken") { game.input.steerLeft = $0 }
            steeringButton("chevron.right", label: "Rechts lenken") { game.input.steerRight = $0 }
        }
    }

    private func steeringButton(_ systemImage: String, label: String, onChange: @escaping (Bool) -> Void) -> some View {
        HoldButton(onChange: onChange) { pressed in
            Image(systemName: systemImage)
                .font(.system(size: 44, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 110, height: 110)
                .background(.black.opacity(pressed ? 0.6 : 0.35), in: .circle)
                .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 3))
        }
        .accessibilityLabel(label)
    }
}

struct PedalControls: View {
    let game: RaceGame

    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            HoldButton(onChange: { game.input.brake = $0 }) { pressed in
                pedal(title: "BREMSE", systemImage: "arrow.down", color: .red, pressed: pressed)
                    .frame(width: 92, height: 110)
            }
            .accessibilityLabel("Bremse")

            HoldButton(onChange: { game.input.throttle = $0 }) { pressed in
                pedal(title: "GAS", systemImage: "arrow.up", color: .green, pressed: pressed)
                    .frame(width: 100, height: 160)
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
