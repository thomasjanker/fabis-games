//
//  TrackMapView.swift
//  fabis-games
//

import SwiftUI

/// A small map of the track layout with the start marked.
struct TrackMapView: View {
    let track: TrackSpec

    var body: some View {
        Canvas { context, size in
            let points = TrackGeometry(spec: track, samplesPerSegment: 8).points
            guard let first = points.first else { return }
            let xs = points.map(\.x)
            let ys = points.map(\.y)
            let minX = xs.min() ?? 0
            let maxX = xs.max() ?? 1
            let minY = ys.min() ?? 0
            let maxY = ys.max() ?? 1
            let scale = min(size.width / CGFloat(maxX - minX), size.height / CGFloat(maxY - minY))
            let offsetX = (size.width - CGFloat(maxX - minX) * scale) / 2
            let offsetY = (size.height - CGFloat(maxY - minY) * scale) / 2

            // The world's +X is to the left when looking down the track, so mirror X for the map.
            func convert(_ p: SIMD2<Float>) -> CGPoint {
                CGPoint(
                    x: size.width - (CGFloat(p.x - minX) * scale + offsetX),
                    y: size.height - (CGFloat(p.y - minY) * scale + offsetY)
                )
            }

            var path = Path()
            path.move(to: convert(first))
            for point in points.dropFirst() {
                path.addLine(to: convert(point))
            }
            path.closeSubpath()
            context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))

            let start = convert(first)
            context.fill(Path(ellipseIn: CGRect(x: start.x - 5, y: start.y - 5, width: 10, height: 10)), with: .color(.red))
        }
        .accessibilityHidden(true)
    }
}
