import ARKit
import SpectaviKit
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        ZStack {
            if ARWorldTrackingConfiguration.isSupported {
                ARCameraView(model: model).ignoresSafeArea()
            } else {
                UnsupportedDeviceView()
            }
            MarkerOverlay().ignoresSafeArea()
            Crosshair(highlighted: model.aimingAt != nil)
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                StatusBar()
                Spacer()
                if model.aimingAt != nil {
                    AimPanel()
                } else {
                    BottomBar()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .sheet(isPresented: $model.isShowingSettings) { SettingsView() }
        .sheet(isPresented: $model.isPickingLandmark) { LandmarkPicker() }
        .sheet(item: $model.selectedMarker, onDismiss: { model.clearHighlight() }) { MarkerDetailSheet(marker: $0) }
        .sheet(item: $model.tap, onDismiss: { model.clearHighlight() }) { TapResultSheet(tap: $0) }
    }
}

/// The aiming point. Taps anywhere identify; the crosshair is for calibration.
struct Crosshair: View {
    var highlighted: Bool

    var body: some View {
        let size: CGFloat = highlighted ? 44 : 22
        ZStack {
            Circle().stroke(lineWidth: highlighted ? 2 : 1.5).frame(width: size, height: size)
            Rectangle().frame(width: 1.5, height: size * 0.5)
            Rectangle().frame(width: size * 0.5, height: 1.5)
        }
        .foregroundStyle(highlighted ? DistanceBand.yellow.color : .white.opacity(0.8))
        .shadow(color: .black.opacity(0.6), radius: 2)
        .animation(.snappy, value: highlighted)
    }
}

struct UnsupportedDeviceView: View {
    var body: some View {
        ContentUnavailableView(
            "Run Spectavi on an iPhone",
            systemImage: "camera.metering.unknown",
            description: Text("The camera view needs ARKit world tracking, which the Simulator does not have."))
    }
}
