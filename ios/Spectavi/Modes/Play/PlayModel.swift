import ARKit
import AudioToolbox
import Observation
import RealityKit
import UIKit

/// Play mode: tap a table or the floor to drop in a creature; tap a creature
/// and it jumps. Pinch, twist and drag to move them.
@MainActor
@Observable
final class PlayModel {
    var species: Species = .blobby
    private(set) var count = 0
    var message: String?

    @ObservationIgnored let scene = ARSceneController(coachingGoal: .horizontalPlane)
    @ObservationIgnored private var anchors: [AnchorEntity] = []

    init() {
        scene.onTap = { [weak self] point in self?.tap(at: point) }
    }

    func tap(at point: CGPoint) {
        if let hit = scene.arView.entity(at: point), let creature = creatureRoot(of: hit) {
            CreatureFactory.hop(creature)
            AudioServicesPlaySystemSound(1104)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        guard let transform = scene.raycast(point, alignment: .horizontal) else {
            message = "Point at a table or the floor, then tap."
            return
        }
        message = nil
        let position = transform.translation
        let anchor = AnchorEntity(world: position)
        let creature = CreatureFactory.make(species)
        // Face the camera, then pop in.
        if let camera = scene.cameraTransform?.translation {
            let yaw = atan2(camera.x - position.x, camera.z - position.z)
            creature.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0])
        }
        let settled = creature.transform
        creature.scale = [0.01, 0.01, 0.01]
        anchor.addChild(creature)
        scene.arView.scene.addAnchor(anchor)
        creature.move(to: settled, relativeTo: anchor, duration: 0.35, timingFunction: .easeOut)
        scene.arView.installGestures([.translation, .rotation, .scale], for: creature)

        anchors.append(anchor)
        count = anchors.count
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func clear() {
        anchors.forEach { scene.arView.scene.removeAnchor($0) }
        anchors.removeAll()
        count = 0
    }

    private func creatureRoot(of entity: Entity) -> Entity? {
        var e: Entity? = entity
        while let current = e {
            if current.name.hasPrefix(CreatureFactory.namePrefix) { return current }
            e = current.parent
        }
        return nil
    }
}
