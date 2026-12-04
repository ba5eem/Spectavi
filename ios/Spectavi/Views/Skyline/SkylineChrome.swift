import SpectaviKit
import SwiftUI

/// Top of the screen: location, calibration and server state.
struct StatusBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                CloseButton { dismiss() }
                Pill(icon: locationIcon, text: locationText, tint: model.locationStatus == .denied ? .red : .primary)
                Button { model.isPickingLandmark = true } label: {
                    Pill(icon: model.calibration == nil ? "scope" : "checkmark.seal.fill",
                         text: calibrationText,
                         tint: model.calibration == nil ? DistanceBand.yellow.color : DistanceBand.green.color)
                }
                .disabled(model.aimingAt != nil)
                if model.demoMode {
                    Pill(icon: "sparkles", text: "Demo city", tint: .cyan)
                }
                Spacer(minLength: 0)
            }
            if case .failed(let message) = model.connection {
                Banner(icon: "exclamationmark.triangle.fill", text: message, tint: .red) { model.isShowingSettings = true }
            } else if let message = model.trackingMessage {
                Banner(icon: "camera.viewfinder", text: message, tint: .orange)
            }
        }
    }

    private var locationIcon: String {
        model.locationStatus == .denied ? "location.slash.fill" : "location.fill"
    }

    private var locationText: String {
        switch model.locationStatus {
        case .denied: "Location off"
        case .waiting: "Finding you…"
        case .ok: model.location.map { "±\(Int($0.horizontalAccuracy)) m" } ?? "Finding you…"
        }
    }

    private var calibrationText: String {
        guard let c = model.calibration else { return "Calibrate" }
        return "On \(c.landmarkName)"
    }
}

/// Bottom of the screen: the distance legend, layer toggles and settings.
struct BottomBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                ForEach([DistanceBand.red, .yellow, .green], id: \.self) { band in
                    HStack(spacing: 4) {
                        Circle().fill(band.color).frame(width: 8, height: 8)
                        Text(band.legend).font(.caption2)
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(.ultraThinMaterial, in: Capsule())

            Spacer(minLength: 0)

            LayerToggle(icon: "building.2.fill", label: "Buildings", isOn: $model.showBuildings)
            LayerToggle(icon: "ferry.fill", label: "Ships", isOn: $model.showShips)
            Button { model.isShowingSettings = true } label: {
                Image(systemName: "gearshape.fill").frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Settings")
        }
        .foregroundStyle(.primary)
    }
}

/// Shown while calibrating: aim at the landmark, then Set.
struct AimPanel: View {
    @Environment(AppModel.self) private var model
    @State private var isWorking = false

    var body: some View {
        VStack(spacing: 12) {
            Text("Put **\(model.aimingAt?.displayName ?? "")** in the crosshair, then tap Set.")
                .multilineTextAlignment(.center)
            if let error = model.calibrationError {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
            HStack {
                Button("Cancel", role: .cancel) { model.aimingAt = nil }
                    .buttonStyle(.bordered)
                Button {
                    isWorking = true
                    Task {
                        await model.finishCalibration()
                        isWorking = false
                    }
                } label: {
                    if isWorking { ProgressView() } else { Text("Set").bold() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
    }
}

private struct LayerToggle: View {
    let icon: String
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            Image(systemName: icon)
                .frame(width: 36, height: 36)
                .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.ultraThinMaterial), in: Circle())
                .foregroundStyle(isOn ? Color.white : Color.secondary)
        }
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "Shown" : "Hidden")
    }
}

private struct Pill: View {
    let icon: String
    let text: String
    var tint: Color = .primary

    var body: some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(.ultraThinMaterial, in: Capsule())
    }
}

private struct Banner: View {
    let icon: String
    let text: String
    let tint: Color
    var action: (() -> Void)?

    var body: some View {
        Button { action?() } label: {
            Label(text, systemImage: icon)
                .font(.caption)
                .foregroundStyle(.white)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(tint.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
        }
        .disabled(action == nil)
    }
}
