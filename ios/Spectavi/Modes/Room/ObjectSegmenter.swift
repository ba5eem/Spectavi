import CoreImage
import CoreVideo
import Vision

/// Finds the object under a tap in a camera frame, entirely on the device:
/// Vision's foreground instance segmentation (the same model behind "lift
/// subject from background" in Photos) gives its silhouette, and image
/// classification names it.
enum ObjectSegmenter {
    struct Result {
        /// The object's bounding box in normalized image coordinates, origin top-left.
        var rect: CGRect
        /// A best-guess name such as "Sofa", if classification was confident.
        var label: String?
    }

    /// - Parameter point: the tap in normalized image coordinates, origin top-left.
    static func segment(_ buffer: CVPixelBuffer, at point: CGPoint) async -> Result? {
        await Task.detached(priority: .userInitiated) { run(buffer, at: point) }.value
    }

    private static func run(_ buffer: CVPixelBuffer, at point: CGPoint) -> Result? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up)
        guard (try? handler.perform([request])) != nil, let observation = request.results?.first else { return nil }
        guard let rect = boundingBox(in: observation.instanceMask, near: point) else { return nil }
        return Result(rect: rect, label: classify(buffer, in: rect))
    }

    /// Bounding box of the instance under `point`, or of the nearest one within a short reach.
    private static func boundingBox(in mask: CVPixelBuffer, near point: CGPoint) -> CGRect? {
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let width = CVPixelBufferGetWidth(mask), height = CVPixelBufferGetHeight(mask)
        let rowBytes = CVPixelBufferGetBytesPerRow(mask)
        func value(_ x: Int, _ y: Int) -> UInt8 { base[y * rowBytes + x] }

        let px = min(width - 1, max(0, Int(point.x * CGFloat(width))))
        let py = min(height - 1, max(0, Int(point.y * CGFloat(height))))
        var instance = value(px, py)
        if instance == 0 {
            // The tap landed just off the silhouette: look outward in growing squares.
            search: for r in stride(from: 2, through: max(width, height) / 10, by: 2) {
                for dy in -r...r {
                    for dx in [-r, r] {
                        let x = px + dx, y = py + dy
                        if x >= 0, y >= 0, x < width, y < height, value(x, y) != 0 { instance = value(x, y); break search }
                    }
                }
            }
        }
        guard instance != 0 else { return nil }

        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where value(x, y) == instance {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX else { return nil }
        return CGRect(x: CGFloat(minX) / CGFloat(width), y: CGFloat(minY) / CGFloat(height),
                      width: CGFloat(maxX - minX + 1) / CGFloat(width), height: CGFloat(maxY - minY + 1) / CGFloat(height))
    }

    /// Names the object from a crop of the frame. The camera sensor is landscape,
    /// so the crop is classified rotated upright.
    private static func classify(_ buffer: CVPixelBuffer, in rect: CGRect) -> String? {
        let image = CIImage(cvPixelBuffer: buffer)
        let e = image.extent
        // Core Image's origin is bottom-left.
        let crop = CGRect(x: e.minX + rect.minX * e.width, y: e.minY + (1 - rect.maxY) * e.height,
                          width: rect.width * e.width, height: rect.height * e.height)
        let request = VNClassifyImageRequest()
        let handler = VNImageRequestHandler(ciImage: image.cropped(to: crop), orientation: .right)
        guard (try? handler.perform([request])) != nil else { return nil }
        let generic: Set<String> = ["structure", "material", "textile", "interior_room", "indoor", "wood_processed", "room"]
        guard let best = request.results?.first(where: { $0.confidence > 0.15 && !generic.contains($0.identifier) }) else { return nil }
        return best.identifier.replacingOccurrences(of: "_", with: " ").capitalized
    }
}
