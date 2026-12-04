import ARKit
import RealityKit
import SwiftUI

/// Owns an ARView for the room-scale modes (Room, Play, Stickers): world
/// tracking with plane detection, Apple's coaching overlay, tap handling,
/// raycasts and photo capture. Each mode adds its own content on top.
@MainActor
final class ARSceneController: NSObject, ARSessionDelegate {
    let arView: ARView
    var onTap: ((CGPoint) -> Void)?
    var onFrame: ((ARFrame) -> Void)?
    private(set) var latestFrame: ARFrame?
    private let coaching = ARCoachingOverlayView()

    init(coachingGoal: ARCoachingOverlayView.Goal = .anyPlane) {
        arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        super.init()
        arView.session.delegate = self
        arView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleTap)))

        coaching.session = arView.session
        coaching.goal = coachingGoal
        coaching.activatesAutomatically = true
        coaching.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        arView.addSubview(coaching)
    }

    func run() {
        guard ARWorldTrackingConfiguration.isSupported else { return }
        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal, .vertical]
        configuration.environmentTexturing = .automatic
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            configuration.sceneReconstruction = .mesh // LiDAR phones: better raycasts against real surfaces
        }
        arView.session.run(configuration)
    }

    func pause() {
        arView.session.pause()
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        onTap?(gesture.location(in: arView))
    }

    /// World transform of the first real surface under a screen point.
    func raycast(_ point: CGPoint, alignment: ARRaycastQuery.TargetAlignment = .any) -> simd_float4x4? {
        arView.raycast(from: point, allowing: .estimatedPlane, alignment: alignment).first?.worldTransform
    }

    var cameraTransform: simd_float4x4? { latestFrame?.camera.transform }

    /// A photo of the camera view with all AR content, saved to the photo library.
    func capturePhoto() {
        arView.snapshot(saveToHDR: false) { image in
            guard let image else { return }
            UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        }
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        MainActor.assumeIsolated {
            latestFrame = frame
            onFrame?(frame)
        }
    }
}

struct ARSceneView: UIViewRepresentable {
    let controller: ARSceneController

    func makeUIView(context: Context) -> ARView {
        controller.run()
        return controller.arView
    }

    func updateUIView(_ view: ARView, context: Context) {}

    static func dismantleUIView(_ view: ARView, coordinator: ()) {
        view.session.pause()
    }
}

extension simd_float4x4 {
    var translation: SIMD3<Float> { SIMD3(columns.3.x, columns.3.y, columns.3.z) }
    /// The direction the camera looks (-z of its transform).
    var forward: SIMD3<Float> { -SIMD3(columns.2.x, columns.2.y, columns.2.z) }
}

/// Shutter button with a white flash, for the AR modes.
struct CaptureButton: View {
    let action: () -> Void
    @State private var flash = false

    var body: some View {
        Button {
            action()
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.easeIn(duration: 0.05)) { flash = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                withAnimation(.easeOut(duration: 0.35)) { flash = false }
            }
        } label: {
            ZStack {
                Circle().stroke(.white, lineWidth: 4).frame(width: 64, height: 64)
                Circle().fill(.white).frame(width: 52, height: 52)
            }
        }
        .accessibilityLabel("Take photo")
        .background {
            Color.white.opacity(flash ? 0.8 : 0).frame(width: 4000, height: 4000).allowsHitTesting(false)
        }
    }
}
