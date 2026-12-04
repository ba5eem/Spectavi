import PhotosUI
import SwiftUI

/// Make stickers from photos, then place them in the room.
struct StickerStudioView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store = StickerStore()
    @State private var pickedItem: PhotosPickerItem?
    @State private var isShowingCamera = false
    @State private var isWorking = false
    @State private var error: String?
    @State private var placing: Sticker?

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 14)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Take a photo of someone, or pick one. Spectavi lifts them out of the background, then you can put them anywhere: on the sofa, at the table, next to you.")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 12) {
                        Button { isShowingCamera = true } label: {
                            Label("Take photo", systemImage: "camera.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))

                        PhotosPicker(selection: $pickedItem, matching: .images) {
                            Label("From Photos", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .controlSize(.large)
                    .disabled(isWorking)

                    if isWorking {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Cutting out…").foregroundStyle(.secondary)
                        }
                    }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)
                    }

                    if store.stickers.isEmpty {
                        ContentUnavailableView("No stickers yet", systemImage: "person.crop.rectangle.stack",
                                               description: Text("Your cut-outs will appear here."))
                            .padding(.top, 30)
                    } else {
                        Text("Your stickers").font(.headline)
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(store.stickers) { sticker in
                                Button { placing = sticker } label: {
                                    Image(uiImage: sticker.image)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(height: 120)
                                        .frame(maxWidth: .infinity)
                                        .padding(8)
                                        .background(Theme.stickers.opacity(0.35), in: RoundedRectangle(cornerRadius: 16))
                                }
                                .contextMenu {
                                    Button("Delete", systemImage: "trash", role: .destructive) { store.delete(sticker) }
                                }
                            }
                        }
                        Text("Tap a sticker to place it. Touch and hold to delete.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(20)
            }
            .background(SpectaviBackground())
            .navigationTitle("Stickers")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { CloseButton { dismiss() } }
            }
        }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    await makeSticker(from: image)
                }
                pickedItem = nil
            }
        }
        .fullScreenCover(isPresented: $isShowingCamera) {
            CameraPicker { image in Task { await makeSticker(from: image) } }
                .ignoresSafeArea()
        }
        .fullScreenCover(item: $placing) { sticker in
            StickerPlaceView(stickers: store.stickers, initial: sticker)
        }
    }

    private func makeSticker(from photo: UIImage) async {
        isWorking = true
        error = nil
        defer { isWorking = false }
        do {
            let cut = try await StickerMaker.cutOut(photo)
            store.add(cut)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// The AR view for placing stickers.
struct StickerPlaceView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var placer = StickerPlacer()
    let stickers: [Sticker]
    let initial: Sticker

    var body: some View {
        ZStack {
            ARSceneView(controller: placer.scene).ignoresSafeArea()
            VStack(spacing: 12) {
                HStack {
                    CloseButton { dismiss() }
                    Spacer()
                    Text("Place sticker").font(.headline)
                    Spacer()
                    Color.clear.frame(width: 36, height: 36)
                }
                HintBanner(text: placer.message ?? "Tap a seat or the floor. Pinch to resize, drag to move.",
                           icon: placer.message == nil ? "hand.tap.fill" : "exclamationmark.circle")
                Spacer()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(stickers) { sticker in
                            Button { placer.selected = sticker } label: {
                                Image(uiImage: sticker.image).resizable().scaledToFit()
                                    .frame(width: 60, height: 70)
                                    .padding(6)
                                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white, lineWidth: placer.selected == sticker ? 3 : 0))
                            }
                        }
                    }
                }
                HStack {
                    RoundToolButton(icon: "arrow.uturn.backward", label: "Undo") { placer.undo() }
                        .disabled(placer.count == 0)
                    Spacer()
                    CaptureButton { placer.scene.capturePhoto() }
                    Spacer()
                    Menu {
                        Picker("Size", selection: $placer.heightM) {
                            Text("Small (50 cm)").tag(Float(0.5))
                            Text("Seated (1 m)").tag(Float(1.0))
                            Text("Standing (1.7 m)").tag(Float(1.7))
                        }
                    } label: {
                        Image(systemName: "ruler")
                            .font(.system(size: 18, weight: .semibold))
                            .frame(width: 48, height: 48)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .foregroundStyle(.primary)
                }
                .padding(.horizontal, 24)
            }
            .padding(16)
        }
        .onAppear { placer.selected = initial }
        .onDisappear { placer.scene.pause() }
    }
}

/// The system camera, for taking a sticker photo.
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
