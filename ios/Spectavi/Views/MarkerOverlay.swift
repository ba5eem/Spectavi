import SpectaviKit
import SwiftUI

/// Labels for every marker in view, positioned by the camera view's projection.
struct MarkerOverlay: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(model.screenMarkers) { item in
                MarkerPin(item: item)
                    .onTapGesture { model.selectedMarker = item.marker }
            }
        }
    }
}

/// A dot on the object, with its label above it, raised when labels would overlap.
private struct MarkerPin: View {
    let item: ScreenMarker
    private let dot: CGFloat = 9
    private let stem: CGFloat = 4

    var body: some View {
        let color = item.marker.band.color
        let height = MarkerLabel.height + item.lift + stem + dot
        VStack(spacing: 0) {
            MarkerLabel(marker: item.marker)
            Rectangle().fill(color.opacity(0.7)).frame(width: 1, height: item.lift + stem)
            Circle().fill(color).frame(width: dot, height: dot)
                .overlay(Circle().stroke(.black.opacity(0.5), lineWidth: 1))
        }
        .fixedSize()
        // Put the dot, not the middle of the stack, on the object.
        .position(x: item.point.x, y: item.point.y - (height - dot) / 2)
    }
}

struct MarkerLabel: View {
    static let height: Double = 34

    /// A cheap width estimate for layout, so labels need not be measured every frame.
    static func estimatedWidth(for marker: Marker) -> Double {
        Double(min(marker.title.count, 22)) * 7.2 + 64
    }

    let marker: Marker

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: marker.symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(marker.band.color)
            VStack(alignment: .leading, spacing: 0) {
                Text(marker.title).font(.caption.weight(.semibold)).lineLimit(1)
                Text(DistanceFormat.short(marker.distanceM)).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: 200, alignment: .leading)
        .padding(.horizontal, 8)
        .frame(height: Self.height)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(marker.band.color.opacity(0.8), lineWidth: 1))
    }
}
