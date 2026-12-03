import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import SpectaviKit

final class BuildingOutlineTests: XCTestCase {
    let origin = LatLon(lat: 10.3, lon: 124.0)

    /// A 40 m square, 300 m north of the origin.
    var square: [LatLon] {
        let c = Geo.destination(from: origin, bearing: 0, meters: 300)
        let n = Geo.destination(from: c, bearing: 0, meters: 20), s = Geo.destination(from: c, bearing: 180, meters: 20)
        return [
            Geo.destination(from: n, bearing: 270, meters: 20), Geo.destination(from: n, bearing: 90, meters: 20),
            Geo.destination(from: s, bearing: 90, meters: 20), Geo.destination(from: s, bearing: 270, meters: 20),
        ]
    }

    func testDecodesServerBuildingAndDropsClosingVertex() throws {
        let ring = (square + [square[0]]).map { "[\($0.lon),\($0.lat)]" }.joined(separator: ",")
        let json = """
        {"id":"tower","name":"Harbour Tower","name_source":"footprint","height_m":null,"levels":12,"source":"OpenStreetMap",
         "geometry":{"type":"MultiPolygon","coordinates":[[[\(ring)]]]}}
        """
        let detail = try JSONDecoder().decode(BuildingDetail.self, from: Data(json.utf8))
        XCTAssertEqual(detail.outline.rings.count, 1)
        XCTAssertEqual(detail.outline.rings[0].count, 4)
        XCTAssertEqual(detail.outline.heightM, 36, "12 floors at 3 m when there is no height")
    }

    func testDecodesPlainPolygonAndRejectsOthers() throws {
        let poly = #"{"type":"Polygon","coordinates":[[[0,0],[1,0],[1,1],[0,0]]]}"#
        XCTAssertEqual(try JSONDecoder().decode(GeoJSONGeometry.self, from: Data(poly.utf8)).outerRings.first?.count, 3)
        let point = #"{"type":"Point","coordinates":[0,0]}"#
        XCTAssertThrowsError(try JSONDecoder().decode(GeoJSONGeometry.self, from: Data(point.utf8)))
    }

    func testWireframeHasRingsFloorLinesAndCorners() {
        let outline = BuildingOutline(rings: [square], heightM: 40)
        let segments = outline.segments(from: origin, eyeHeightM: 1.6, floorLines: 3)
        // 5 horizontal rings (base, 3 floor lines, roof) of 4 edges, plus 4 verticals.
        XCTAssertEqual(segments.count, 5 * 4 + 4)
        let ys = Set(segments.flatMap { [$0.0.y, $0.1.y] }.map { ($0 * 10).rounded() / 10 })
        XCTAssertEqual(ys.count, 5)
        XCTAssertEqual(ys.min()!, -1.6, accuracy: 0.1, "base sits on the ground, below the eye")
        XCTAssertEqual(ys.max()!, 38.4, accuracy: 0.1, "roof is 40 m up")
        // The building is ahead (north, -z) and straddles the centre line.
        XCTAssertTrue(segments.allSatisfy { $0.0.z < -270 && $0.0.z > -330 })
        XCTAssertEqual(outline.center.map { Geo.distance(from: origin, to: $0) } ?? 0, 300, accuracy: 0.5)
    }

    func testRoundTowerIsThinnedAndGetsFewVerticals() {
        let c = Geo.destination(from: origin, bearing: 45, meters: 500)
        let circle = (0..<200).map { Geo.destination(from: c, bearing: Double($0) * 1.8, meters: 15) }
        let segments = BuildingOutline(rings: [circle], heightM: 60).segments(from: origin, eyeHeightM: 1.6, floorLines: 0, maxVertices: 48)
        XCTAssertEqual(segments.count, 2 * 48 + 12)
    }

    func testClientFetchesBuildingByID() async throws {
        let fake = FakeTransport()
        fake.body = Data(#"{"id":"a b","name":null,"height_m":20.5,"levels":null,"source":null,"geometry":{"type":"Polygon","coordinates":[[[0,0],[1,0],[1,1]]]}}"#.utf8)
        let detail = try await SpectaviClient(baseURL: URL(string: "http://h:3000")!, transport: fake).building(id: "a b")
        XCTAssertEqual(fake.requests.first?.url?.absoluteString, "http://h:3000/buildings/a%20b")
        XCTAssertEqual(detail.heightM, 20.5)
    }
}
