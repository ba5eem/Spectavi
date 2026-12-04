import RealityKit
import UIKit

/// Friendly creatures for Play mode, built from simple shapes so the app needs
/// no 3D asset files. Each faces +z, stands on its origin, and bobs gently.
enum Species: String, CaseIterable, Identifiable {
    case blobby, hoppy, buzzy, spike, octo

    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    var color: UIColor {
        switch self {
        case .blobby: UIColor(red: 0.35, green: 0.85, blue: 0.45, alpha: 1)
        case .hoppy: UIColor(red: 1.0, green: 0.6, blue: 0.75, alpha: 1)
        case .buzzy: UIColor(red: 1.0, green: 0.82, blue: 0.2, alpha: 1)
        case .spike: UIColor(red: 0.35, green: 0.6, blue: 1.0, alpha: 1)
        case .octo: UIColor(red: 0.7, green: 0.45, blue: 1.0, alpha: 1)
        }
    }

    /// Shown on the picker buttons.
    var emoji: String {
        switch self {
        case .blobby: "🟢"
        case .hoppy: "🐰"
        case .buzzy: "🐝"
        case .spike: "🦕"
        case .octo: "🐙"
        }
    }
}

enum CreatureFactory {
    static let namePrefix = "creature:"

    /// A creature about the size of a toy (12 to 16 cm), ready to place.
    static func make(_ species: Species) -> ModelEntity {
        let root = ModelEntity()
        root.name = namePrefix + species.rawValue
        let body = Entity()
        root.addChild(body)

        let skin = SimpleMaterial(color: species.color, roughness: 0.35, isMetallic: false)
        let r: Float = 0.06

        let torso = ModelEntity(mesh: .generateSphere(radius: r), materials: [skin])
        torso.position.y = r
        torso.scale = species == .blobby ? [1.1, 0.85, 1.1] : [1, 1, 1]
        body.addChild(torso)
        addEyes(to: body, radius: r, height: r * 1.25)

        switch species {
        case .blobby:
            let tip = ModelEntity(mesh: .generateSphere(radius: r * 0.18), materials: [SimpleMaterial(color: .systemYellow, isMetallic: false)])
            tip.position = [0, r * 2.15, 0]
            let stalk = ModelEntity(mesh: .generateBox(size: [r * 0.08, r * 0.5, r * 0.08]), materials: [skin])
            stalk.position = [0, r * 1.85, 0]
            body.addChild(stalk)
            body.addChild(tip)
        case .hoppy:
            for side: Float in [-1, 1] {
                let ear = ModelEntity(mesh: .generateBox(size: [r * 0.35, r * 1.3, r * 0.15], cornerRadius: r * 0.15), materials: [skin])
                ear.position = [side * r * 0.4, r * 2.2, 0]
                ear.orientation = simd_quatf(angle: side * 0.2, axis: [0, 0, 1])
                body.addChild(ear)
            }
        case .buzzy:
            let stripe = SimpleMaterial(color: .black, roughness: 0.5, isMetallic: false)
            for y: Float in [0.75, 1.15] {
                let band = ModelEntity(mesh: .generateBox(size: [r * 2.02, r * 0.18, r * 2.02], cornerRadius: r * 0.09), materials: [stripe])
                band.position.y = r * y
                band.scale = [0.98, 1, 0.98]
                body.addChild(band)
            }
            let wingMaterial = SimpleMaterial(color: UIColor.white.withAlphaComponent(0.6), roughness: 0.2, isMetallic: false)
            for side: Float in [-1, 1] {
                let wing = ModelEntity(mesh: .generateBox(size: [r * 0.9, r * 0.05, r * 0.6], cornerRadius: r * 0.02), materials: [wingMaterial])
                wing.position = [side * r * 0.8, r * 1.9, -r * 0.2]
                wing.orientation = simd_quatf(angle: side * 0.5, axis: [0, 0, 1])
                body.addChild(wing)
            }
        case .spike:
            let spikeMaterial = SimpleMaterial(color: .systemTeal, roughness: 0.4, isMetallic: false)
            for i in 0..<4 {
                let spike = ModelEntity(mesh: .generateBox(size: [r * 0.08, r * 0.35, r * 0.35]), materials: [spikeMaterial])
                let angle = Float(i) * 0.45 - 0.2
                spike.position = [0, r + cos(angle) * r * 1.02, -sin(angle) * r * 1.02]
                spike.orientation = simd_quatf(angle: .pi / 4 - angle, axis: [1, 0, 0])
                body.addChild(spike)
            }
        case .octo:
            for i in 0..<6 {
                let a = Float(i) / 6 * 2 * .pi
                let leg = ModelEntity(mesh: .generateSphere(radius: r * 0.22), materials: [skin])
                leg.position = [cos(a) * r * 0.85, r * 0.15, sin(a) * r * 0.85]
                leg.scale = [1, 0.6, 1]
                body.addChild(leg)
            }
            torso.position.y = r * 1.2
        }

        addBob(to: body)
        root.generateCollisionShapes(recursive: true)
        return root
    }

    private static func addEyes(to body: Entity, radius r: Float, height: Float) {
        let white = SimpleMaterial(color: .white, roughness: 0.2, isMetallic: false)
        let black = SimpleMaterial(color: .black, roughness: 0.1, isMetallic: false)
        for side: Float in [-1, 1] {
            let eye = ModelEntity(mesh: .generateSphere(radius: r * 0.28), materials: [white])
            eye.position = [side * r * 0.38, height, r * 0.78]
            let pupil = ModelEntity(mesh: .generateSphere(radius: r * 0.14), materials: [black])
            pupil.position = [0, 0, r * 0.18]
            eye.addChild(pupil)
            body.addChild(eye)
        }
    }

    /// Endless gentle up-and-down, a little different for each creature.
    private static func addBob(to body: Entity) {
        var up = body.transform
        up.translation.y += 0.012
        let bob = FromToByAnimation<Transform>(
            from: body.transform, to: up, duration: Double.random(in: 0.5...0.8),
            timing: .easeInOut, bindTarget: .transform, repeatMode: .autoReverse)
        if let resource = try? AnimationResource.generate(with: bob) {
            body.playAnimation(resource)
        }
    }

    /// A happy jump when tapped.
    static func hop(_ creature: Entity) {
        guard let parent = creature.parent else { return }
        let rest = creature.transform
        var top = rest
        top.translation.y += 0.08
        top.rotation = rest.rotation * simd_quatf(angle: .pi / 2, axis: [0, 1, 0]) // a half twirl
        creature.move(to: top, relativeTo: parent, duration: 0.2, timingFunction: .easeOut)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            creature.move(to: rest, relativeTo: parent, duration: 0.25, timingFunction: .easeIn)
        }
    }
}
