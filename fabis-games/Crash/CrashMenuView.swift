//
//  CrashMenuView.swift
//  fabis-games
//

import SwiftUI

/// Start screen of the crash test: every car of the collection can be crashed.
struct CrashMenuView: View {
    let progress: PlayerProgress
    @Binding var selectedCar: CarSpec
    let onStart: () -> Void
    let onBack: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    static let cars = CarSpec.all + CarSpec.offroadCars

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.12, green: 0.12, blue: 0.14), Color(red: 0.35, green: 0.25, blue: 0.05)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            HStack(spacing: isCompact ? 14 : 24) {
                VStack(spacing: isCompact ? 6 : 12) {
                    HStack(spacing: 12) {
                        BackToHubButton(isCompact: isCompact, action: onBack)
                        Text("FABIS CRASHTEST")
                            .font(.system(size: isCompact ? 22 : 34, weight: .black, design: .rounded))
                            .italic()
                            .foregroundStyle(LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    ZStack {
                        CarPreviewView(car: selectedCar)
                            .id(selectedCar.id)
                        HStack {
                            arrowButton("chevron.left", label: "Vorheriges Auto") { switchCar(by: -1) }
                            Spacer()
                            arrowButton("chevron.right", label: "Nächstes Auto") { switchCar(by: 1) }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white.opacity(0.05), in: .rect(cornerRadius: isCompact ? 16 : 24))

                    VStack(spacing: 2) {
                        Text(selectedCar.name).font(isCompact ? .headline : .title.bold())
                        Text("Testauto \((Self.cars.firstIndex(of: selectedCar) ?? 0) + 1) von \(Self.cars.count)")
                            .font(isCompact ? .caption : .subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: isCompact ? 8 : 14) {
                    HStack {
                        Text("So geht's").font(isCompact ? .headline : .title2.bold())
                        Spacer()
                        WalletBadge(coins: progress.coins, isCompact: isCompact)
                    }
                    .foregroundStyle(.white)
                    ScrollView {
                        VStack(alignment: .leading, spacing: isCompact ? 6 : 10) {
                            rule("car.2.fill", "Alle Autos aus allen Spielen dürfen gecrasht werden.")
                            rule("square.and.pencil", "Stell vor dem Start Hindernisse auf die 600 m lange Bahn: Rampen, Fässer, Kisten, Stroh, Beton, Pylonen und ein Schrottauto.")
                            rule("steeringwheel.slash", "Lenken geht nicht – nur Gas, Bremse und Fahrtregler.")
                            rule("rectangle.portrait.fill", "Am Ende wartet die Betonwand!")
                            rule("hammer.fill", "Das Auto explodiert nicht, bekommt aber Dellen, verliert Teile und Räder – jeder Crash sieht anders aus.")
                            rule("centsign.circle.fill", "Je größer der Schaden, desto mehr Münzen (bis zu 20).")
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    StartButton(isCompact: isCompact, action: onStart)
                }
                .frame(width: isCompact ? 290 : 330)
            }
            .padding(isCompact ? 12 : 24)
        }
    }

    private func rule(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).frame(width: 26).foregroundStyle(.yellow)
            Text(text).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
        }
        .font(isCompact ? .caption : .body)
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
        let cars = Self.cars
        guard let index = cars.firstIndex(of: selectedCar) else { return }
        selectedCar = cars[(index + offset + cars.count) % cars.count]
    }
}
