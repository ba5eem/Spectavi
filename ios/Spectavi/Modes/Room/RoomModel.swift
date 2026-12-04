import ARKit
import Observation
import RealityKit
import SpectaviKit
import UIKit

/// Room mode: tap any real object and Spectavi wraps it in a measured 3D grid.
@MainActor
@Observable
final class RoomModel {
    struct WrappedObject: Identifiable {
        let id = UUID()
        let box: OrientedBox
        let name: String
        let anchor: AnchorEntity
    }

    struct Label: Identifiable {
        let id: UUID
        let point: CGPoint
        let name: String
        let dimensions: String
    }

    private(set) var objects: [WrappedObject] = []
    private(set) var labels: [Label] = []
    private(set) var isWorking = false
    var message: String?

    @ObservationIgnored let scene = ARSceneController()
    @ObservationIgnored private var lastLabelUpdate = 0.0

    init() {
        scene.onTap = { [weak self] point in self?.wrap(at: point) }
        scene.onFrame = { [weak self] frame in self?.updateLabels(frame) }
    }

    func undo() {
        guard let last = objects.popLast() else { return }
        scene.arView.scene.removeAnchor(last.anchor)
    }

    func clear() {
        objects.forEach { scene.arView.scene.removeAnchor($0.anchor) }
        objects.removeAll()
    }

    // MARK: Wrapping an object

    func wrap(at point: CGPoint) {
        guard !isWorking, let frame = scene.latestFrame else { return }
        guard let hit = scene.raycast(point)?.translation else {
            message = "Couldn't find a surface there. Move the phone slowly so it can see the room, then try again."
            return
        }
        isWorking = true
        message = nil
        let view = scene.arView
        let size = view.bounds.size
        let toImage = frame.displayTransform(for: .portrait, viewportSize: size).inverted()
        let tapInImage = CGPoint(x: point.x / size.width, y: point.y / size.height).applying(toImage)

        Task {
            let found = await ObjectSegmenter.segment(frame.capturedImage, at: tapInImage)
            defer { isWorking = false }
            let viewRect = found.map { screenRect(fromImage: $0.rect, frame: frame, size: size) }
                ?? CGRect(x: point.x - size.width * 0.15, y: point.y - size.height * 0.1, width: size.width * 0.3, height: size.height * 0.2)
            guard let box = fitBox(viewRect: viewRect, hit: hit, frame: frame) else {
                message = "That's too close to measure. Step back a little."
                return
            }
            let anchor = WireframeEntity.make(for: box)
            view.scene.addAnchor(anchor)
            objects.append(WrappedObject(box: box, name: found?.label ?? "Object", anchor: anchor))
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    /// Image-space rectangle (sensor orientation) to a screen rectangle.
    private func screenRect(fromImage rect: CGRect, frame: ARFrame, size: CGSize) -> CGRect {
        let toView = frame.displayTransform(for: .portrait, viewportSize: size)
        let corners = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                       CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)]
            .map { $0.applying(toView) }
            .map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        let xs = corners.map(\.x), ys = corners.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    private func fitBox(viewRect: CGRect, hit: SIMD3<Float>, frame: ARFrame) -> OrientedBox? {
        let view = scene.arView
        let cameraT = frame.camera.transform
        let camera = cameraT.translation
        var flat = cameraT.forward
        flat.y = 0
        guard simd_length(flat) > 1e-3 else { return nil } // looking straight down
        flat = simd_normalize(flat)
        let right = SIMD3<Float>(-flat.z, 0, flat.x)
        let depth = simd_dot(hit - camera, flat)
        guard depth > 0.2 else { return nil }

        // Where rays through the silhouette's edges meet the upright plane at the tapped depth.
        func onPlane(_ p: CGPoint) -> SIMD3<Float>? {
            guard let ray = view.ray(through: p) else { return nil }
            let along = simd_dot(ray.direction, flat)
            guard along > 1e-3 else { return nil }
            return ray.origin + ray.direction * (depth / along)
        }
        guard let left = onPlane(CGPoint(x: viewRect.minX, y: viewRect.midY)),
              let rightEdge = onPlane(CGPoint(x: viewRect.maxX, y: viewRect.midY)),
              let top = onPlane(CGPoint(x: viewRect.midX, y: viewRect.minY)),
              let bottom = onPlane(CGPoint(x: viewRect.midX, y: viewRect.maxY)) else { return nil }

        let front = BoxFit.FrontRect(
            minRight: Double(simd_dot(left - camera, right)), maxRight: Double(simd_dot(rightEdge - camera, right)),
            minY: Double(bottom.y), maxY: Double(top.y), depth: Double(depth))

        // Feature points ARKit tracked on the object reveal how deep it is.
        let points: [CameraSpace.Vector] = (frame.rawFeaturePoints?.points ?? []).compactMap { p in
            let d = simd_dot(p - camera, flat)
            guard d > depth - 0.4, d < depth + 2.0, let s = view.project(p), viewRect.contains(s) else { return nil }
            return CameraSpace.Vector(Double(p.x), Double(p.y), Double(p.z))
        }

        // The highest detected floor or table plane below the tap.
        let floorY = frame.anchors.compactMap { $0 as? ARPlaneAnchor }
            .filter { $0.alignment == .horizontal && $0.transform.translation.y < hit.y - 0.05 }
            .map { Double($0.transform.translation.y) }
            .max()

        return BoxFit.fit(camera: CameraSpace.Vector(Double(camera.x), Double(camera.y), Double(camera.z)),
                          forward: CameraSpace.Vector(Double(flat.x), 0, Double(flat.z)),
                          front: front, points: points, floorY: floorY)
    }

    // MARK: Labels

    private func updateLabels(_ frame: ARFrame) {
        guard frame.timestamp - lastLabelUpdate > 1.0 / 30 else { return }
        lastLabelUpdate = frame.timestamp
        let camera = frame.camera.transform
        labels = objects.compactMap { object in
            let c = object.box.center
            let top = SIMD3<Float>(Float(c.x), Float(c.y + object.box.size.y / 2 + 0.1), Float(c.z))
            guard simd_dot(simd_normalize(top - camera.translation), camera.forward) > 0.2,
                  let p = scene.arView.project(top) else { return nil }
            return Label(id: object.id, point: p, name: object.name, dimensions: object.box.dimensions)
        }
    }
}
