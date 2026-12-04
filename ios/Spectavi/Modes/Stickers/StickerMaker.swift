import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import Vision

/// Lifts the subject (a person, a pet, an object) out of a photo and gives it
/// a white sticker border. Runs on the device with Vision.
enum StickerMaker {
    enum Failure: LocalizedError {
        case noSubject
        var errorDescription: String? { "Couldn't find a person or object to cut out. Try a photo with a clear subject." }
    }

    static func cutOut(_ photo: UIImage) async throws -> UIImage {
        try await Task.detached(priority: .userInitiated) { try run(photo) }.value
    }

    private static let context = CIContext()

    private static func run(_ photo: UIImage) throws -> UIImage {
        let upright = photo.uprightCGImage()
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: upright, orientation: .up)
        try handler.perform([request])
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else { throw Failure.noSubject }
        let cut = try observation.generateMaskedImage(ofInstances: observation.allInstances, from: handler, croppedToInstancesExtent: true)
        let subject = CIImage(cvPixelBuffer: cut)
        let outlined = addBorder(to: subject)
        guard let cg = context.createCGImage(outlined, from: outlined.extent) else { throw Failure.noSubject }
        return UIImage(cgImage: cg)
    }

    /// White border around the subject's silhouette, like a printed sticker.
    private static func addBorder(to subject: CIImage) -> CIImage {
        let radius = max(subject.extent.width, subject.extent.height) * 0.02
        let padded = subject.transformed(by: CGAffineTransform(translationX: radius * 2, y: radius * 2))
        let canvas = padded.extent.insetBy(dx: -radius * 2, dy: -radius * 2)

        let dilate = CIFilter.morphologyMaximum()
        dilate.inputImage = padded.clampedToExtent().cropped(to: canvas)
        dilate.radius = Float(radius)
        let silhouette = dilate.outputImage?.cropped(to: canvas) ?? padded

        // Paint the grown silhouette white, using its alpha as the mask.
        let white = CIImage(color: .white).cropped(to: canvas)
        let blend = CIFilter.blendWithAlphaMask()
        blend.inputImage = white
        blend.backgroundImage = CIImage(color: .clear).cropped(to: canvas)
        blend.maskImage = silhouette
        let border = blend.outputImage ?? silhouette

        return padded.composited(over: border).cropped(to: canvas)
    }
}

extension UIImage {
    /// The photo redrawn so its pixels are upright, whatever the camera's orientation.
    func uprightCGImage() -> CGImage {
        if imageOrientation == .up, let cg = cgImage { return cg }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let maxSide: CGFloat = 2048 // plenty for a sticker, and keeps Vision fast
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let image = UIGraphicsImageRenderer(size: target, format: format).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
        return image.cgImage!
    }
}
