import ARKit
import RealityKit
import SpectaviKit
import SwiftUI

/// Full-screen camera feed with world tracking aligned to gravity and true north.
///
/// Nothing is rendered in 3D. Each frame, every marker's direction (from GPS
/// and the server's coordinates) is turned into a point in the AR frame and
/// projected to the screen, so labels stay pinned as the phone moves: ARKit's
/// visual tracking is far steadier than the raw compass.
struct ARCameraView: UIViewRepresentable {
    let model: AppModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        view.session.delegate = context.coordinator
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap)))
        context.coordinator.view = view
        model.camera = context.coordinator
        context.coordinator.restart()
        return view
    }

    func updateUIView(_ view: ARView, context: Context) {}

    static func dismantleUIView(_ view: ARView, coordinator: Coordinator) {
        view.session.pause()
    }

    @MainActor
    final class Coordinator: NSObject, ARSessionDelegate, CameraControl {
        let model: AppModel
        weak var view: ARView?
        private var lastProjection = 0.0

        /// Markers are projected from a point this far along their direction.
        /// Only the direction matters, and a near point avoids the far clip plane.
        private let projectionDistance: Float = 50

        init(model: AppModel) {
            self.model = model
        }

        // MARK: CameraControl

        func restart() {
            let configuration = ARWorldTrackingConfiguration()
            configuration.worldAlignment = .gravityAndHeading
            view?.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
            model.trackingDidReset()
        }

        func centerDirection() -> CameraSpace.Vector? {
            guard let view else { return nil }
            return direction(at: CGPoint(x: view.bounds.midX, y: view.bounds.midY))
        }

        // MARK: Taps

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard model.aimingAt == nil, let view, let direction = direction(at: gesture.location(in: view)) else { return }
            model.identify(direction: direction)
        }

        private func direction(at point: CGPoint) -> CameraSpace.Vector? {
            guard let ray = view?.ray(through: point) else { return nil }
            return CameraSpace.Vector(Double(ray.direction.x), Double(ray.direction.y), Double(ray.direction.z))
        }

        // MARK: ARSessionDelegate (called on the main queue)

        nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
            let transform = frame.camera.transform
            let timestamp = frame.timestamp
            MainActor.assumeIsolated { projectMarkers(camera: transform, timestamp: timestamp) }
        }

        nonisolated func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
            let message: String? = switch camera.trackingState {
            case .normal: nil
            case .notAvailable: "Camera tracking is not available."
            case .limited(.initializing): "Starting the camera…"
            case .limited(.excessiveMotion): "Move the phone more slowly."
            case .limited(.insufficientFeatures): "Point at something with more detail."
            case .limited: "Camera tracking is limited."
            }
            MainActor.assumeIsolated { model.trackingMessage = message }
        }

        nonisolated func sessionInterruptionEnded(_ session: ARSession) {
            MainActor.assumeIsolated { restart() }
        }

        nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
            let message = error.localizedDescription
            MainActor.assumeIsolated { model.trackingMessage = message }
        }

        // MARK: Projection

        private func projectMarkers(camera: simd_float4x4, timestamp: TimeInterval) {
            guard timestamp - lastProjection >= 1.0 / 30, let view, let observer = model.position else { return }
            lastProjection = timestamp

            let eye = SIMD3<Float>(camera.columns.3.x, camera.columns.3.y, camera.columns.3.z)
            let forward = -SIMD3<Float>(camera.columns.2.x, camera.columns.2.y, camera.columns.2.z)
            let calibration = model.calibration?.offsetDeg ?? 0
            let visible = view.bounds.insetBy(dx: -30, dy: -30)

            var projected: [(Marker, CGPoint)] = []
            for marker in model.markers() {
                let offset = CameraSpace.offset(from: observer, to: marker.position, targetHeightM: marker.heightM,
                                                eyeHeightM: model.eyeHeightM, calibrationDeg: calibration)
                var direction = SIMD3<Float>(Float(offset.x), Float(offset.y), Float(offset.z))
                let length = simd_length(direction)
                guard length > 1 else { continue }
                direction /= length
                guard simd_dot(direction, forward) > 0.25,
                      let point = view.project(eye + direction * projectionDistance),
                      visible.contains(point) else { continue }
                projected.append((marker, point))
            }

            let lifts = LabelLayout.lifts(for: projected.map { marker, point in
                LabelLayout.Item(id: marker.id, x: point.x, y: point.y,
                                 width: MarkerLabel.estimatedWidth(for: marker), height: MarkerLabel.height,
                                 priority: marker.distanceM)
            })
            model.screenMarkers = projected.compactMap { marker, point in
                lifts[marker.id].map { ScreenMarker(marker: marker, point: point, lift: $0) }
            }

            projectOutline(view: view, eye: eye, forward: forward, observer: observer, calibration: calibration)
        }

        /// Projects the selected building's wireframe. All its points are scaled
        /// towards the eye by the same factor, which leaves the picture unchanged
        /// but keeps them inside the camera's clip range.
        private func projectOutline(view: ARView, eye: SIMD3<Float>, forward: SIMD3<Float>, observer: LatLon, calibration: Double) {
            guard let outline = model.highlight?.outline, let center = outline.center else {
                if !model.outlineSegments.isEmpty { model.outlineSegments = [] }
                return
            }
            let scale = projectionDistance / Float(max(Geo.distance(from: observer, to: center), 1))
            func screenPoint(_ v: CameraSpace.Vector) -> CGPoint? {
                let p = SIMD3<Float>(Float(v.x), Float(v.y), Float(v.z))
                guard simd_dot(simd_normalize(p), forward) > 0.1 else { return nil } // behind or beside the camera
                return view.project(eye + p * scale)
            }
            model.outlineSegments = outline
                .segments(from: observer, eyeHeightM: model.eyeHeightM, calibrationDeg: calibration)
                .compactMap { a, b in
                    guard let pa = screenPoint(a), let pb = screenPoint(b) else { return nil }
                    return ScreenSegment(from: pa, to: pb)
                }
        }
    }
}
