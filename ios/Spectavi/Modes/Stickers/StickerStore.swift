import Observation
import UIKit

struct Sticker: Identifiable, Equatable {
    let id: UUID
    let image: UIImage
}

/// Stickers saved as PNG files in the app's Documents folder.
@MainActor
@Observable
final class StickerStore {
    private(set) var stickers: [Sticker] = []

    private let folder: URL = {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Stickers", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    init() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        stickers = files
            .filter { $0.pathExtension == "png" }
            .sorted { (date($0) ?? .distantPast) > (date($1) ?? .distantPast) }
            .compactMap { url in
                guard let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
                      let image = UIImage(contentsOfFile: url.path) else { return nil }
                return Sticker(id: id, image: image)
            }
    }

    @discardableResult
    func add(_ image: UIImage) -> Sticker {
        let sticker = Sticker(id: UUID(), image: image)
        try? image.pngData()?.write(to: url(for: sticker))
        stickers.insert(sticker, at: 0)
        return sticker
    }

    func delete(_ sticker: Sticker) {
        try? FileManager.default.removeItem(at: url(for: sticker))
        stickers.removeAll { $0.id == sticker.id }
    }

    private func url(for sticker: Sticker) -> URL {
        folder.appendingPathComponent("\(sticker.id.uuidString).png")
    }

    private func date(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
    }
}
