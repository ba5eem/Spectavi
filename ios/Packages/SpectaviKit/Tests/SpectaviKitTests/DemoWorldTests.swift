import XCTest
@testable import SpectaviKit

final class DemoWorldTests: XCTestCase {
    let anchor = LatLon(lat: 44.98, lon: -93.27) // works anywhere, Minnesota included
    lazy var world = DemoWorld(anchor: anchor, start: Date())

    func testNearbyHasBuildingsAndShipsWithBands() async throws {
        let r = try await world.nearby(at: anchor, radiusM: 3000, shipRadiusM: nil, limit: 40)
        XCTAssertEqual(r.buildings.count, DemoWorld.sites.count)
        XCTAssertFalse(r.ships.isEmpty)
        let tower = try XCTUnwrap(r.buildings.first { $0.name == "Harbour Tower" })
        XCTAssertEqual(tower.distanceM, 650, accuracy: 1)
        XCTAssertEqual(tower.bearingDeg, 12, accuracy: 0.1)
        XCTAssertEqual(tower.band, .red)
    }

    func testIdentifyFindsTheBuildingAtTheHeading() async throws {
        let r = try await world.identify(IdentifyRequest(position: anchor, headingDeg: 71, headingSigmaDeg: 3, include: [.buildings]))
        XCTAssertEqual(r.buildings.first?.name, "Clock Tower")
        XCTAssertTrue(r.ships.isEmpty)
    }

    func testCalibrateReturnsTheCompassError() async throws {
        let r = try await world.calibrate(CalibrateRequest(position: anchor, buildingId: "demo-cathedral", measuredHeadingDeg: 130))
        XCTAssertEqual(r.offsetDeg, 7, accuracy: 0.1)
    }

    func testFootprintIsCentredOnTheSite() async throws {
        let detail = try await world.building(id: "demo-market-hall")
        let outline = detail.outline
        XCTAssertEqual(outline.rings.first?.count, 4)
        XCTAssertEqual(outline.heightM, 12)
        let c = try XCTUnwrap(outline.center)
        XCTAssertEqual(Geo.distance(from: anchor, to: c), 260, accuracy: 1)
    }

    func testShipsMove() {
        let route = DemoWorld.routes[0]
        let a = world.state(of: route, at: world.start).position
        let b = world.state(of: route, at: world.start.addingTimeInterval(60)).position
        // 14 knots for a minute is 432 m of arc on a 500 m loop: a 419 m chord.
        let arc = 14 * 1852.0 / 60, chord = 2 * 500 * sin(arc / 500 / 2)
        XCTAssertEqual(Geo.distance(from: a, to: b), chord, accuracy: 1)
    }
}
