import XCTest
@testable import SpectaviKit

final class CameraSpaceTests: XCTestCase {
    let origin = LatLon(lat: 10.3, lon: 124.0)

    func testTargetDueNorthIsMinusZ() {
        let target = Geo.destination(from: origin, bearing: 0, meters: 500)
        let v = CameraSpace.offset(from: origin, to: target, targetHeightM: 31.6, eyeHeightM: 1.6)
        XCTAssertEqual(v.x, 0, accuracy: 0.01)
        XCTAssertEqual(v.z, -500, accuracy: 0.01)
        XCTAssertEqual(v.y, 30 - Geo.curvatureDrop(atDistance: 500), accuracy: 0.001)
    }

    func testTargetDueEastIsPlusX() {
        let target = Geo.destination(from: origin, bearing: 90, meters: 800)
        let v = CameraSpace.offset(from: origin, to: target, targetHeightM: 0, eyeHeightM: 0)
        XCTAssertEqual(v.x, 800, accuracy: 0.05)
        XCTAssertEqual(v.z, 0, accuracy: 0.05)
    }

    func testCurvatureHidesALowShipFarAway() {
        // About 1.4 m of drop at 5 km (with refraction), so a 1 m buoy sits below eye level at the beach.
        XCTAssertEqual(Geo.curvatureDrop(atDistance: 5000), 1.71, accuracy: 0.01)
    }

    func testHeadingOfDirectionRoundTrips() {
        for bearing in [0.0, 37, 90, 181, 270, 359] {
            let target = Geo.destination(from: origin, bearing: bearing, meters: 1000)
            let v = CameraSpace.offset(from: origin, to: target, targetHeightM: 0, eyeHeightM: 0)
            let h = CameraSpace.heading(of: v)
            XCTAssertEqual(Geo.angleDiff(h.headingDeg, bearing), 0, accuracy: 0.01)
        }
    }

    func testPitch() {
        let h = CameraSpace.heading(of: .init(0, 1, -1))
        XCTAssertEqual(h.pitchDeg, 45, accuracy: 1e-9)
        XCTAssertEqual(h.headingDeg, 0, accuracy: 1e-9)
    }

    /// The core of calibration: if ARKit's north is off by +8 degrees, a building
    /// at true bearing 60 appears at AR bearing 52. Placing markers and reading
    /// taps with the same offset must agree with the truth.
    func testCalibrationIsConsistentBetweenPlacementAndTaps() {
        let calibration = 8.0
        let target = Geo.destination(from: origin, bearing: 60, meters: 1200)
        let v = CameraSpace.offset(from: origin, to: target, targetHeightM: 0, eyeHeightM: 0, calibrationDeg: calibration)
        XCTAssertEqual(CameraSpace.rawBearing(of: v), 52, accuracy: 0.01)
        XCTAssertEqual(CameraSpace.heading(of: v, calibrationDeg: calibration).headingDeg, 60, accuracy: 0.01)
        XCTAssertEqual(HeadingCalibration.offset(trueBearingDeg: 60, measuredDeg: 52), 8, accuracy: 1e-9)
    }

    func testCalibrationOffsetWrapsAroundNorth() {
        XCTAssertEqual(HeadingCalibration.offset(trueBearingDeg: 2, measuredDeg: 355), 7, accuracy: 1e-9)
        XCTAssertEqual(HeadingCalibration.offset(trueBearingDeg: 355, measuredDeg: 2), -7, accuracy: 1e-9)
    }

    func testHeadingSigma() {
        XCTAssertEqual(HeadingCalibration.headingSigma(calibrated: true, compassAccuracyDeg: 30), 3)
        XCTAssertEqual(HeadingCalibration.headingSigma(calibrated: false, compassAccuracyDeg: 2), 5)
        XCTAssertEqual(HeadingCalibration.headingSigma(calibrated: false, compassAccuracyDeg: 12), 12)
        XCTAssertEqual(HeadingCalibration.headingSigma(calibrated: false, compassAccuracyDeg: -1), 10, "negative means invalid")
    }

    func testEyeHeight() {
        XCTAssertEqual(EyeHeight.meters(floor: 1), 1.6)
        XCTAssertEqual(EyeHeight.meters(floor: 13), 37.6)
    }
}
