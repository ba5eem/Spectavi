import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import SpectaviKit

/// Records requests and replies with canned JSON.
final class FakeTransport: HTTPTransport, @unchecked Sendable {
    var requests: [URLRequest] = []
    var status = 200
    var body = Data()

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (body, response)
    }
}

final class ClientTests: XCTestCase {
    let base = URL(string: "http://192.168.1.20:3000")!

    func testServerURLParsing() throws {
        XCTAssertEqual(try SpectaviClient.serverURL(from: "192.168.1.20:3000").absoluteString, "http://192.168.1.20:3000")
        XCTAssertEqual(try SpectaviClient.serverURL(from: " my-mac.local:3000/ ").absoluteString, "http://my-mac.local:3000")
        XCTAssertEqual(try SpectaviClient.serverURL(from: "100.101.102.103:3000").absoluteString, "http://100.101.102.103:3000")
        XCTAssertEqual(try SpectaviClient.serverURL(from: "abc-def.trycloudflare.com").absoluteString, "https://abc-def.trycloudflare.com")
        XCTAssertEqual(try SpectaviClient.serverURL(from: "http://example.com:8080").absoluteString, "http://example.com:8080")
        XCTAssertThrowsError(try SpectaviClient.serverURL(from: ""))
        XCTAssertThrowsError(try SpectaviClient.serverURL(from: "not a url"))
        XCTAssertThrowsError(try SpectaviClient.serverURL(from: "ftp://example.com"))
    }

    func testNearbyBuildsQueryAndDecodes() async throws {
        let fake = FakeTransport()
        fake.body = Data(Fixtures.nearby.utf8)
        let client = SpectaviClient(baseURL: base, transport: fake)
        let r = try await client.nearby(at: LatLon(lat: 10.3, lon: 124.0), radiusM: 1500, limit: 10)

        let url = try XCTUnwrap(fake.requests.first?.url)
        XCTAssertEqual(url.path, "/nearby")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") }),
                       ["lat": "10.3", "lon": "124.0", "radiusM": "1500", "limit": "10"])

        XCTAssertEqual(r.buildings.first?.name, "Harbour Tower")
        XCTAssertEqual(r.buildings.first?.band, .red)
        XCTAssertEqual(r.ships.first?.displayName, "OCEAN JET 8")
        XCTAssertEqual(r.ships.first?.band, .yellow)
        XCTAssertNil(r.ships.first?.destination)
    }

    func testIdentifyPostsJSONAndDecodes() async throws {
        let fake = FakeTransport()
        fake.body = Data(Fixtures.identify.utf8)
        let client = SpectaviClient(baseURL: base, transport: fake)
        let body = IdentifyRequest(position: LatLon(lat: 10.3, lon: 124.0), headingDeg: 90, pitchDeg: 2, headingSigmaDeg: 3, eyeHeightM: 37.6)
        let r = try await client.identify(body)

        let request = try XCTUnwrap(fake.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let sent = try JSONDecoder().decode(IdentifyRequest.self, from: try XCTUnwrap(request.httpBody))
        XCTAssertEqual(sent, body)
        let json = try XCTUnwrap(String(data: request.httpBody!, encoding: .utf8))
        XCTAssertFalse(json.contains("include"), "unset options are left out so the server's defaults apply")

        XCTAssertEqual(r.buildings.first?.displayName, "Harbour Tower")
        XCTAssertEqual(r.buildings.first?.confidence, 0.82)
        XCTAssertEqual(r.ships.count, 0)
        XCTAssertFalse(r.isEmpty)
    }

    func testErrors() async {
        let fake = FakeTransport()
        let client = SpectaviClient(baseURL: base, transport: fake)

        fake.status = 404
        fake.body = Data(#"{"error":"building not found"}"#.utf8)
        await XCTAssertThrowsAsync(try await client.calibrate(.init(position: .init(lat: 0, lon: 0), buildingId: "x", measuredHeadingDeg: 0)), SpectaviError.notFound)

        fake.status = 400
        fake.body = Data(#"{"statusCode":400,"error":"Bad Request","message":"body/lat must be <= 90"}"#.utf8)
        await XCTAssertThrowsAsync(try await client.health(), SpectaviError.http(status: 400, message: "body/lat must be <= 90"))
    }
}

func XCTAssertThrowsAsync<T>(_ expression: @autoclosure () async throws -> T, _ expected: SpectaviError,
                             file: StaticString = #filePath, line: UInt = #line) async {
    do {
        _ = try await expression()
        XCTFail("expected \(expected)", file: file, line: line)
    } catch {
        XCTAssertEqual(error as? SpectaviError, expected, file: file, line: line)
    }
}

/// Responses captured in the shape the server returns.
enum Fixtures {
    static let nearby = """
    {"buildings":[{"kind":"building","id":"08b1","name":"Harbour Tower","displayName":"Harbour Tower","heightM":90,"levels":null,
      "center":{"lat":10.3,"lon":124.0036},"distanceM":400,"bearingDeg":90,"band":"red"}],
     "ships":[{"kind":"ship","mmsi":548000001,"name":"OCEAN JET 8","shipType":60,"category":"Passenger ship","destination":null,
      "sogKnots":20,"cogDeg":null,"headingDeg":null,"position":{"lat":10.3,"lon":123.977},"distanceM":2500,"bearingDeg":270,
      "band":"yellow","ageSeconds":12}]}
    """

    static let identify = """
    {"buildings":[{"kind":"building","id":"08b1","name":"Harbour Tower","displayName":"Harbour Tower","nameSource":"footprint",
      "heightM":90,"levels":null,"source":"OpenStreetMap","center":{"lat":10.3,"lon":124.0036},"distanceM":380,"band":"red",
      "offsetDeg":-0.5,"confidence":0.82}],"ships":[]}
    """
}
