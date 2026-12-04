import Foundation

/// Everything the app asks of a Spectavi backend. `SpectaviClient` talks to the
/// real server; `DemoWorld` answers on the device with a simulated city, so the
/// app can be tried anywhere with no server at all.
public protocol SpectaviService: Sendable {
    func health() async throws -> Bool
    func nearby(at position: LatLon, radiusM: Double?, shipRadiusM: Double?, limit: Int?) async throws -> NearbyResponse
    func identify(_ body: IdentifyRequest) async throws -> IdentifyResponse
    func calibrate(_ body: CalibrateRequest) async throws -> CalibrateResponse
    func building(id: String) async throws -> BuildingDetail
}

extension SpectaviClient: SpectaviService {}

extension BuildingDetail {
    public init(id: String, name: String?, heightM: Double?, levels: Int?, source: String?, footprint: [LatLon]) {
        self.id = id
        self.name = name
        self.heightM = heightM
        self.levels = levels
        self.source = source
        geometry = GeoJSONGeometry(ring: footprint)
    }
}

extension GeoJSONGeometry {
    /// A single-polygon geometry from one closed or open ring.
    public init(ring: [LatLon]) {
        type = "Polygon"
        let closed = ring.first == ring.last ? ring : ring + ring.prefix(1)
        polygons = [[closed.map { [$0.lon, $0.lat] }]]
    }
}
