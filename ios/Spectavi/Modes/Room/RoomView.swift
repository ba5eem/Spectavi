import SwiftUI

struct RoomView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = RoomModel()

    var body: some View {
        ZStack {
            ARSceneView(controller: model.scene).ignoresSafeArea()

            ForEach(model.labels) { label in
                VStack(spacing: 1) {
                    Text(label.name).font(.subheadline.weight(.semibold))
                    Text(label.dimensions).font(.caption.monospacedDigit()).foregroundStyle(Theme.cyan)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.cyan.opacity(0.7), lineWidth: 1))
                .position(label.point)
                .allowsHitTesting(false)
            }
            .ignoresSafeArea()

            if model.isWorking {
                ProgressView()
                    .controlSize(.large)
                    .padding(20)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }

            VStack(spacing: 12) {
                HStack {
                    CloseButton { dismiss() }
                    Spacer()
                    Text("Room").font(.headline)
                    Spacer()
                    Color.clear.frame(width: 36, height: 36)
                }
                HintBanner(text: model.message ?? (model.objects.isEmpty ? "Tap a sofa, chair or table to wrap it in a grid" : "\(model.objects.count) wrapped. Tap another object."),
                           icon: model.message == nil ? "hand.tap.fill" : "exclamationmark.circle")
                    .animation(.snappy, value: model.message)
                Spacer()
                HStack {
                    RoundToolButton(icon: "arrow.uturn.backward", label: "Undo") { model.undo() }
                        .disabled(model.objects.isEmpty)
                    Spacer()
                    CaptureButton { model.scene.capturePhoto() }
                    Spacer()
                    RoundToolButton(icon: "trash", label: "Clear all") { model.clear() }
                        .disabled(model.objects.isEmpty)
                }
                .padding(.horizontal, 24)
            }
            .padding(16)
        }
        .onDisappear { model.scene.pause() }
    }
}

struct RoundToolButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 48, height: 48)
                .background(.ultraThinMaterial, in: Circle())
        }
        .foregroundStyle(.primary)
        .accessibilityLabel(label)
    }
}
