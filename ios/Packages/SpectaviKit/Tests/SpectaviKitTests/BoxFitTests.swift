import XCTest
@testable import SpectaviKit

final class BoxFitTests: XCTestCase {
    typealias V = CameraSpace.Vector

    /// Camera at eye height looking north (-z) at a 2 m wide sofa 3 m away.
    let camera = V(0, 1.5, 0)
    let front = BoxFit.FrontRect(minRight: -1, maxRight: 1, minY: 0.05, maxY: 0.85, depth: 3)

    func testGuessesDepthWithoutFeaturePoints() {
        let box = BoxFit.fit(camera: camera, forward: V(0, -0.3, -1), front: front, points: [], floorY: 0)
        XCTAssertEqual(box.size.x, 2, accuracy: 1e-9)
        XCTAssertEqual(box.size.y, 0.85, accuracy: 1e-9, "dropped to the floor")
        XCTAssertEqual(box.size.z, 1.2, accuracy: 1e-9, "60% of width, capped at 1.2 m")
        XCTAssertEqual(box.center.z, -3.6, accuracy: 1e-9)
        XCTAssertEqual(box.yaw, 0, accuracy: 1e-9)
        XCTAssertEqual(box.dimensions, "2.0 × 1.2 × 0.8 m")
    }

    func testFeaturePointsSetTheDepth() {
        // Points on the sofa, 3.0 to 3.9 m away, plus two strays on the wall at 6 m.
        var points = (0..<40).map { i in V(-0.9 + Double(i % 10) * 0.2, 0.2 + Double(i % 4) * 0.15, -3.0 - Double(i / 10) * 0.3) }
        points += [V(0, 1, -6), V(0.2, 1.2, -6)]
        let box = BoxFit.fit(camera: camera, forward: V(0, 0, -1), front: front, points: points, floorY: nil)
        XCTAssertEqual(box.size.z, 0.9, accuracy: 0.01, "strays beyond the 90th percentile are ignored")
        XCTAssertEqual(box.center.z, -3.45, accuracy: 0.01)
    }

    func testYawFollowsTheCamera() {
        // Looking east (+x): the box's front must face west, back at the camera.
        let box = BoxFit.fit(camera: camera, forward: V(1, 0, 0), front: front, points: [], floorY: nil)
        XCTAssertEqual(box.yaw, -Double.pi / 2, accuracy: 1e-9)
        XCTAssertEqual(box.center.x, 3.6, accuracy: 1e-9)
        XCTAssertEqual(box.center.z, 0, accuracy: 1e-9, "centred on the view line")
    }

    func testFloorFarBelowIsIgnored() {
        // A shelf at chest height above a floor 1.5 m down should not be stretched to it.
        let shelf = BoxFit.FrontRect(minRight: -0.3, maxRight: 0.3, minY: 1.6, maxY: 1.9, depth: 1)
        let box = BoxFit.fit(camera: camera, forward: V(0, 0, -1), front: shelf, points: [], floorY: 0)
        XCTAssertEqual(box.size.y, 0.3, accuracy: 1e-9)
    }

    func testGridOnACubeIsTwelveEdgesWhenCoarse() {
        XCTAssertEqual(BoxFit.gridSegments(size: V(0.2, 0.2, 0.2)).count, 12)
    }

    func testGridLinesStayOnTheSurface() {
        let size = V(2, 0.8, 1)
        let lines = BoxFit.gridSegments(size: size, spacing: 0.25)
        XCTAssertGreaterThan(lines.count, 12)
        for (a, b) in lines {
            // Every point must lie on at least one face of the box.
            for p in [a, b] {
                let onFace = (0..<3).contains { abs(abs(p[$0]) - size[$0] / 2) < 1e-9 }
                XCTAssertTrue(onFace, "\(p) is inside the box")
            }
        }
    }
}
