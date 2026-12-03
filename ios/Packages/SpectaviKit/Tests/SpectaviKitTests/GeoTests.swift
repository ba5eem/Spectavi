import XCTest
@testable import SpectaviKit

final class GeoTests: XCTestCase {
    let origin = LatLon(lat: 10.3, lon: 124.0)

    func testBearingAndDistanceRoundTrip() {
        for bearing in stride(from: 0.0, to: 360, by: 45) {
            let p = Geo.destination(from: origin, bearing: bearing, meters: 2500)
            XCTAssertEqual(Geo.distance(from: origin, to: p), 2500, accuracy: 0.01)
            XCTAssertEqual(Geo.angleDiff(Geo.bearing(from: origin, to: p), bearing), 0, accuracy: 0.01)
        }
    }

    func testMatchesServerReferenceValues() {
        // Same inputs as server/test/geo.test.ts: one degree of latitude.
        XCTAssertEqual(Geo.distance(from: LatLon(lat: 0, lon: 0), to: LatLon(lat: 1, lon: 0)), 111_195, accuracy: 1)
        XCTAssertEqual(Geo.bearing(from: LatLon(lat: 0, lon: 0), to: LatLon(lat: 0, lon: 1)), 90, accuracy: 1e-9)
    }

    func testAngleHelpers() {
        XCTAssertEqual(Geo.normalize(-10), 350)
        XCTAssertEqual(Geo.normalize(725), 5)
        XCTAssertEqual(Geo.angleDiff(10, 350), 20)
        XCTAssertEqual(Geo.angleDiff(350, 10), -20)
        XCTAssertEqual(Geo.angleDiff(180, 0), 180)
    }

    func testDistanceBandsMatchAishud() {
        XCTAssertEqual(DistanceBand(meters: 1000), .red)
        XCTAssertEqual(DistanceBand(meters: 1610), .yellow)
        XCTAssertEqual(DistanceBand(meters: 3300), .green)
        XCTAssertEqual(DistanceBand(meters: 5000), .grey)
    }

    func testDeadReckoning() {
        // 10 knots due east for one minute is 308.7 m.
        let p = Geo.deadReckon(origin, speedKnots: 10, courseDeg: 90, seconds: 60)
        XCTAssertEqual(Geo.distance(from: origin, to: p), 308.67, accuracy: 0.1)
        XCTAssertEqual(Geo.bearing(from: origin, to: p), 90, accuracy: 0.01)
        XCTAssertEqual(Geo.deadReckon(origin, speedKnots: 0.1, courseDeg: 90, seconds: 60), origin, "anchored ships stay put")
        XCTAssertEqual(Geo.deadReckon(origin, speedKnots: nil, courseDeg: 90, seconds: 60), origin)
    }

    func testDistanceFormat() {
        XCTAssertEqual(DistanceFormat.short(123), "120 m")
        XCTAssertEqual(DistanceFormat.short(1609.344 * 0.8), "0.8 mi")
        XCTAssertEqual(DistanceFormat.short(1609.344 * 12.4), "12 mi")
    }
}
