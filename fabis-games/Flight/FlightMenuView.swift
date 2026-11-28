//
//  FlightMenuView.swift
//  fabis-games
//

import SwiftUI

/// Start screen of the stunt flight game: choose a plane and a course.
struct FlightMenuView: View {
    let progress: PlayerProgress
    @Binding var selectedPlane: PlaneSpec
    @Binding var selectedCourse: FlightCourseSpec
    let onStart: () -> Void
    let onBack: () -> Void

    @AppStorage(FlightSteeringMode.storageKey) private var steeringMode: FlightSteeringMode = .tilt
    @AppStorage(ObstacleSetting.flightKey) private var obstacles: ObstacleSetting = .on
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.06, green: 0.12, blue: 0.25), Color(red: 0.1, green: 0.2, blue: 0.35)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            HStack(spacing: isCompact ? 14 : 24) {
                planeSelection
                courseSelection
                    .frame(width: isCompact ? 290 : 330)
            }
            .padding(isCompact ? 12 : 24)
        }
    }

    // MARK: - Plane

    private var planeSelection: some View {
        VStack(spacing: isCompact ? 6 : 12) {
            HStack(spacing: 12) {
                BackToHubButton(isCompact: isCompact, action: onBack)
                Text("FABIS STUNTFLUG")
                    .font(.system(size: isCompact ? 22 : 34, weight: .black, design: .rounded))
                    .italic()
                    .foregroundStyle(LinearGradient(colors: [.cyan, .white], startPoint: .leading, endPoint: .trailing))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                boosterShop
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                TurntablePreview(modelID: selectedPlane.id + (hasBoosters ? "-boost" : ""), cameraPosition: [8.5, 3.6, 10],
                                 cameraTarget: [0, 1.3, 0], modelHeight: 1.6) {
                    PlaneFactory.build(selectedPlane, withBoosters: hasBoosters).root
                }
                if !progress.isUnlocked(item: selectedPlane.itemID, price: selectedPlane.price) {
                    VStack {
                        LockedBadge(price: selectedPlane.price)
                            .font(isCompact ? .headline : .title3.bold())
                            .padding(.top, isCompact ? 8 : 16)
                        Spacer()
                    }
                }
                HStack {
                    arrowButton("chevron.left", label: "Vorheriges Flugzeug") { switchPlane(by: -1) }
                    Spacer()
                    arrowButton("chevron.right", label: "Nächstes Flugzeug") { switchPlane(by: 1) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white.opacity(0.06), in: .rect(cornerRadius: isCompact ? 16 : 24))

            HStack(alignment: .center, spacing: isCompact ? 12 : 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedPlane.name)
                        .font(isCompact ? .headline : .title.bold())
                    Text(selectedPlane.tagline)
                        .font(isCompact ? .caption : .subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(minWidth: isCompact ? 120 : 180, alignment: .leading)

                VStack(spacing: isCompact ? 3 : 6) {
                    StatBar(title: "Tempo", value: selectedPlane.speedRating, isCompact: isCompact)
                    StatBar(title: "Wendigkeit", value: selectedPlane.agilityRating, isCompact: isCompact)
                    StatBar(title: "Stunts", value: selectedPlane.stuntRating, isCompact: isCompact)
                }
            }
            .foregroundStyle(.white)
        }
    }

    private var hasBoosters: Bool {
        progress.isUnlocked(item: FlightGame.boostItemID, price: FlightGame.boostPrice)
    }

    /// One-time purchase of the booster nozzles for all planes.
    @ViewBuilder
    private var boosterShop: some View {
        if hasBoosters {
            Label("Düsen", systemImage: "checkmark.circle.fill")
                .font(isCompact ? .caption.bold() : .headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, isCompact ? 6 : 8)
                .background(.green.opacity(0.6), in: .capsule)
                .accessibilityLabel("Düsen gekauft")
        } else {
            let canAfford = progress.coins >= FlightGame.boostPrice
            Button {
                progress.buy(item: FlightGame.boostItemID, price: FlightGame.boostPrice)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                    Text(isCompact ? "Düsen" : "Düsen kaufen")
                        .lineLimit(1)
                    CoinLabel(amount: FlightGame.boostPrice)
                }
                .font(isCompact ? .caption.bold() : .headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, isCompact ? 6 : 8)
                .background(canAfford ? AnyShapeStyle(Color.red) : AnyShapeStyle(.white.opacity(0.15)), in: .capsule)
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

    private func switchPlane(by offset: Int) {
        let planes = PlaneSpec.all
        guard let index = planes.firstIndex(of: selectedPlane) else { return }
        selectedPlane = planes[(index + offset + planes.count) % planes.count]
    }

    // MARK: - Course

    private var courseSelection: some View {
        VStack(alignment: .leading, spacing: isCompact ? 8 : 12) {
            HStack {
                Text("Parcours")
                    .font(isCompact ? .headline : .title2.bold())
                Spacer()
                WalletBadge(coins: progress.coins, isCompact: isCompact)
            }
            .foregroundStyle(.white)

            ScrollView {
                VStack(alignment: .leading, spacing: isCompact ? 8 : 12) {
                    ForEach(FlightCourseSpec.all) { course in
                        Button {
                            selectedCourse = course
                        } label: {
                            CourseCard(course: course, isSelected: course == selectedCourse,
                                       isLocked: !progress.isUnlocked(item: course.itemID, price: course.price),
                                       isCompact: isCompact)
                        }
                        .buttonStyle(.plain)
                    }
                    OptionPicker(title: "Steuerung", options: FlightSteeringMode.allCases, selection: $steeringMode, isCompact: isCompact) {
                        ($0.title, $0.systemImage)
                    }
                    .padding(.top, isCompact ? 0 : 8)
                    OptionPicker(title: "Hindernisse", options: ObstacleSetting.allCases, selection: $obstacles, isCompact: isCompact) {
                        ($0.title, $0.systemImage)
                    }
                    .padding(.bottom, 2)
                }
            }
            .scrollBounceBehavior(.basedOnSize)

            actionButton
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        if !progress.isUnlocked(item: selectedPlane.itemID, price: selectedPlane.price) {
            PurchaseButton(title: "Flugzeug kaufen", price: selectedPlane.price, coins: progress.coins, isCompact: isCompact) {
                progress.buy(item: selectedPlane.itemID, price: selectedPlane.price)
            }
        } else if !progress.isUnlocked(item: selectedCourse.itemID, price: selectedCourse.price) {
            PurchaseButton(title: "Parcours kaufen", price: selectedCourse.price, coins: progress.coins, isCompact: isCompact) {
                progress.buy(item: selectedCourse.itemID, price: selectedCourse.price)
            }
        } else {
            StartButton(isCompact: isCompact, action: onStart)
        }
    }
}

private struct CourseCard: View {
    let course: FlightCourseSpec
    let isSelected: Bool
    let isLocked: Bool
    var isCompact = false

    var body: some View {
        HStack(spacing: isCompact ? 10 : 14) {
            CourseMapView(course: course)
                .frame(width: isCompact ? 38 : 70, height: isCompact ? 38 : 70)
                .padding(isCompact ? 4 : 6)
                .background(.black.opacity(0.25), in: .rect(cornerRadius: isCompact ? 8 : 12))

            VStack(alignment: .leading, spacing: isCompact ? 1 : 3) {
                Text(course.name)
                    .font(isCompact ? .subheadline.bold() : .headline)
                if !isCompact {
                    Text(course.tagline)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                }
                if isLocked {
                    LockedBadge(price: course.price)
                        .font(.caption.bold())
                } else {
                    Text("\(course.stunts.count) Stunts")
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
        switch course.theme {
        case .forest: Color(red: 0.15, green: 0.45, blue: 0.2)
        case .desert: Color(red: 0.75, green: 0.45, blue: 0.15)
        case .snow: Color(red: 0.3, green: 0.5, blue: 0.75)
        }
    }
}

/// Top-down map of a flight path with start (green) and finish (red).
private struct CourseMapView: View {
    let course: FlightCourseSpec

    var body: some View {
        Canvas { context, size in
            let points = course.points.map { SIMD2<Float>($0.x, $0.z) }
            guard let first = points.first, let last = points.last else { return }
            let xs = points.map(\.x), ys = points.map(\.y)
            let minX = xs.min() ?? 0, maxX = xs.max() ?? 1, minY = ys.min() ?? 0, maxY = ys.max() ?? 1
            let scale = min(size.width / CGFloat(max(maxX - minX, 1)), size.height / CGFloat(max(maxY - minY, 1)))
            let offsetX = (size.width - CGFloat(maxX - minX) * scale) / 2
            let offsetY = (size.height - CGFloat(maxY - minY) * scale) / 2
            // Mirror X so the map matches the view from above with +Z pointing up.
            func convert(_ p: SIMD2<Float>) -> CGPoint {
                CGPoint(x: size.width - (CGFloat(p.x - minX) * scale + offsetX),
                        y: size.height - (CGFloat(p.y - minY) * scale + offsetY))
            }
            var path = Path()
            path.move(to: convert(first))
            for point in points.dropFirst() { path.addLine(to: convert(point)) }
            context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [5, 4]))
            for (point, color) in [(first, Color.green), (last, Color.red)] {
                let c = convert(point)
                context.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}
