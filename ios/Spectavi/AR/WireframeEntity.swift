import RealityKit
import SpectaviKit
import UIKit

/// Builds glowing grid wireframes in RealityKit, the same look the Skyline
/// mode draws around buildings, for real objects in a room.
enum WireframeEntity {
    static let color = UIColor(red: 0.35, green: 0.9, blue: 1.0, alpha: 1)

    /// A grid box for `box`, anchored in the world, that grows in when added.
    static func make(for box: OrientedBox) -> AnchorEntity {
        let anchor = AnchorEntity(world: SIMD3<Float>(Float(box.center.x), Float(box.center.y), Float(box.center.z)))
        let frame = Entity()
        frame.orientation = simd_quatf(angle: Float(box.yaw), axis: [0, 1, 0])

        let core = UnlitMaterial(color: color)
        let glow = UnlitMaterial(color: color.withAlphaComponent(0.25))
        let thin: Float = 0.004

        for (a, b) in BoxFit.gridSegments(size: box.size) {
            let p = SIMD3<Float>(Float(a.x), Float(a.y), Float(a.z))
            let q = SIMD3<Float>(Float(b.x), Float(b.y), Float(b.z))
            frame.addChild(line(from: p, to: q, thickness: thin, material: core))
            frame.addChild(line(from: p, to: q, thickness: thin * 3, material: glow))
        }
        anchor.addChild(frame)

        // Grow in from the floor.
        frame.scale = [1, 0.01, 1]
        frame.position.y = -Float(box.size.y) / 2
        var settled = frame.transform
        settled.scale = [1, 1, 1]
        settled.translation = .zero
        frame.move(to: settled, relativeTo: anchor, duration: 0.45, timingFunction: .easeOut)
        return anchor
    }

    /// A thin bar from `p` to `q`.
    static func line(from p: SIMD3<Float>, to q: SIMD3<Float>, thickness: Float, material: RealityKit.Material) -> ModelEntity {
        let delta = q - p
        let length = simd_length(delta)
        let bar = ModelEntity(mesh: .generateBox(size: [thickness, thickness, max(length, thickness)]), materials: [material])
        bar.position = (p + q) / 2
        if length > 1e-5 {
            bar.orientation = simd_quatf(from: [0, 0, 1], to: delta / length)
        }
        return bar
    }
}
