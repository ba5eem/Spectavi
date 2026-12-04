import ARKit
import Observation
import RealityKit
import UIKit

/// Places a cut-out sticker in the room as a life-size standee: tap a seat or
/// the floor and the person appears there, facing you. Drag, pinch and twist to adjust.
@MainActor
@Observable
final class StickerPlacer {
    var selected: Sticker?
    private(set) var count = 0
    var message: String?
    /// Height of a placed sticker in metres: about a seated adult.
    var heightM: Float = 1.0

    @ObservationIgnored let scene = ARSceneController()
    @ObservationIgnored private var anchors: [AnchorEntity] = []
    @ObservationIgnored private var textures: [UUID: TextureResource] = [:]

    init() {
        scene.onTap = { [weak self] point in self?.place(at: point) }
    }

    func place(at point: CGPoint) {
        guard let sticker = selected else {
            message = "Pick a sticker first."
            return
        }
        guard let transform = scene.raycast(point, alignment: .horizontal) else {
            message = "Point at a seat, table or the floor, then tap."
            return
        }
        guard let entity = makeStandee(for: sticker) else { return }
        message = nil
        let position = transform.translation
        let anchor = AnchorEntity(world: position)
        if let camera = scene.cameraTransform?.translation {
            entity.orientation = simd_quatf(angle: atan2(camera.x - position.x, camera.z - position.z), axis: [0, 1, 0])
        }
        let settled = entity.transform
        entity.scale = [0.01, 0.01, 0.01]
        anchor.addChild(entity)
        scene.arView.scene.addAnchor(anchor)
        entity.move(to: settled, relativeTo: anchor, duration: 0.3, timingFunction: .easeOut)
        scene.arView.installGestures([.translation, .rotation, .scale], for: entity)
        anchors.append(anchor)
        count = anchors.count
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func undo() {
        guard let last = anchors.popLast() else { return }
        scene.arView.scene.removeAnchor(last)
        count = anchors.count
    }

    /// An upright picture, bottom edge on the anchor, visible from both sides.
    private func makeStandee(for sticker: Sticker) -> ModelEntity? {
        guard let cg = sticker.image.cgImage else { return nil }
        let texture: TextureResource
        if let cached = textures[sticker.id] {
            texture = cached
        } else {
            guard let made = try? TextureResource.generate(from: cg, options: .init(semantic: .color)) else { return nil }
            textures[sticker.id] = made
            texture = made
        }
        var material = UnlitMaterial()
        material.color = .init(tint: .white, texture: .init(texture))
        material.blending = .transparent(opacity: .init(floatLiteral: 1))

        let aspect = Float(cg.width) / Float(cg.height)
        let width = heightM * aspect
        let root = ModelEntity()
        for flip: Float in [0, .pi] { // two faces so it never disappears from behind
            let face = ModelEntity(mesh: .generatePlane(width: width, height: heightM), materials: [material])
            face.position.y = heightM / 2
            face.orientation = simd_quatf(angle: flip, axis: [0, 1, 0])
            root.addChild(face)
        }
        root.collision = CollisionComponent(shapes: [.generateBox(width: width, height: heightM, depth: 0.05).offsetBy(translation: [0, heightM / 2, 0])])
        return root
    }
}
