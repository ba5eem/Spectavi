import SwiftUI

struct PlayView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = PlayModel()

    var body: some View {
        ZStack {
            ARSceneView(controller: model.scene).ignoresSafeArea()

            VStack(spacing: 12) {
                HStack {
                    CloseButton { dismiss() }
                    Spacer()
                    Text(model.count == 0 ? "Play" : "\(model.count) friend\(model.count == 1 ? "" : "s")")
                        .font(.headline)
                    Spacer()
                    Color.clear.frame(width: 36, height: 36)
                }
                HintBanner(text: model.message ?? "Tap a table or the floor to add \(model.species.name)!",
                           icon: model.message == nil ? "sparkles" : "exclamationmark.circle")
                Spacer()

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Species.allCases) { s in
                            Button { model.species = s } label: {
                                VStack(spacing: 4) {
                                    Text(s.emoji).font(.system(size: 34))
                                    Text(s.name).font(.caption.weight(.bold))
                                }
                                .frame(width: 76, height: 76)
                                .background(Color(s.color).opacity(model.species == s ? 0.9 : 0.35), in: RoundedRectangle(cornerRadius: 20))
                                .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white, lineWidth: model.species == s ? 3 : 0))
                                .scaleEffect(model.species == s ? 1.08 : 1)
                                .animation(.bouncy, value: model.species)
                            }
                            .foregroundStyle(.white)
                            .accessibilityLabel(s.name)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 6)
                }

                HStack {
                    Color.clear.frame(width: 48, height: 48)
                    Spacer()
                    CaptureButton { model.scene.capturePhoto() }
                    Spacer()
                    RoundToolButton(icon: "trash", label: "Clear all") { model.clear() }
                        .disabled(model.count == 0)
                }
                .padding(.horizontal, 24)
            }
            .padding(16)
        }
        .onDisappear { model.scene.pause() }
    }
}
