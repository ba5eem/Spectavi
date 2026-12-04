import Foundation

/// A small simulated city and harbour, laid out around wherever the user is.
///
/// Demo mode lets anyone try Spectavi with no server: on a sofa in Minnesota,
/// at a desk, or in a store demo. Buildings sit at fixed bearings and distances
/// from an anchor point; ships sail slow loops so their markers visibly move.
/// It implements the same `SpectaviService` as the real client, so every
/// screen and flow is exercised exactly as it would be against the server.
public struct DemoWorld: SpectaviService {
    public let anchor: LatLon
    public let start: Date

    public init(anchor: LatLon, start: Date = .now) {
        self.anchor = anchor
        self.start = start
    }

    struct Site {
        let id: String
        let name: String
        let bearing: Double
        let distanceM: Double
        let heightM: Double
        let widthM: Double
    }

    struct Route {
        let mmsi: Int
        let name: String
        let shipType: Int
        let destination: String
        /// Centre of the loop, as bearing and distance from the anchor.
        let bearing: Double
        let distanceM: Double
        let radiusM: Double
        let knots: Double
    }

    static let sites: [Site] = [
        Site(id: "demo-harbour-tower", name: "Harbour Tower", bearing: 12, distanceM: 650, heightM: 120, widthM: 40),
        Site(id: "demo-grand-hotel", name: "Grand Hotel", bearing: 38, distanceM: 420, heightM: 64, widthM: 55),
        Site(id: "demo-clock-tower", name: "Clock Tower", bearing: 71, distanceM: 300, heightM: 38, widthM: 14),
        Site(id: "demo-city-museum", name: "City Museum", bearing: 104, distanceM: 520, heightM: 22, widthM: 80),
        Site(id: "demo-cathedral", name: "Cathedral", bearing: 137, distanceM: 880, heightM: 55, widthM: 45),
        Site(id: "demo-market-hall", name: "Market Hall", bearing: 168, distanceM: 260, heightM: 12, widthM: 70),
        Site(id: "demo-stadium", name: "Stadium", bearing: 205, distanceM: 1400, heightM: 35, widthM: 220),
        Site(id: "demo-observatory", name: "Observatory", bearing: 238, distanceM: 1900, heightM: 25, widthM: 30),
        Site(id: "demo-ferry-terminal", name: "Ferry Terminal", bearing: 272, distanceM: 750, heightM: 18, widthM: 90),
        Site(id: "demo-lighthouse", name: "Lighthouse", bearing: 298, distanceM: 2600, heightM: 32, widthM: 10),
        Site(id: "demo-radio-mast", name: "Radio Mast", bearing: 322, distanceM: 1700, heightM: 150, widthM: 12),
        Site(id: "demo-library", name: "Public Library", bearing: 348, distanceM: 380, heightM: 28, widthM: 50),
    ]

    static let routes: [Route] = [
        Route(mmsi: 900000001, name: "OCEAN STAR 7", shipType: 60, destination: "ISLAND PORT", bearing: 270, distanceM: 1500, radiusM: 500, knots: 14),
        Route(mmsi: 900000002, name: "CORAL QUEEN", shipType: 60, destination: "NORTH BAY", bearing: 300, distanceM: 2600, radiusM: 900, knots: 18),
        Route(mmsi: 900000003, name: "BLUE MARLIN", shipType: 70, destination: "CONTAINER PIER", bearing: 245, distanceM: 4000, radiusM: 700, knots: 9),
        Route(mmsi: 900000004, name: "HARBOUR TUG 3", shipType: 52, destination: "BERTH 4", bearing: 285, distanceM: 900, radiusM: 200, knots: 6),
        Route(mmsi: 900000005, name: "SEA BREEZE", shipType: 36, destination: "MARINA", bearing: 320, distanceM: 1200, radiusM: 300, knots: 5),
    ]

    func center(of site: Site) -> LatLon {
        Geo.destination(from: anchor, bearing: site.bearing, meters: site.distanceM)
    }

    /// A ship's position and course at `date`: it runs clockwise round its loop.
    func state(of route: Route, at date: Date) -> (position: LatLon, courseDeg: Double) {
        let loopCenter = Geo.destination(from: anchor, bearing: route.bearing, meters: route.distanceM)
        let metersPerSecond = route.knots * 1852 / 3600
        let angle = Geo.normalize(Double(route.mmsi % 360) + Geo.deg(metersPerSecond * date.timeIntervalSince(start) / route.radiusM))
        return (Geo.destination(from: loopCenter, bearing: angle, meters: route.radiusM), Geo.normalize(angle + 90))
    }

    // MARK: SpectaviService

    public func health() async throws -> Bool { true }

    public func nearby(at position: LatLon, radiusM: Double?, shipRadiusM: Double?, limit: Int?) async throws -> NearbyResponse {
        let now = Date()
        let buildings = Self.sites.map { site in
            let c = center(of: site)
            let d = Geo.distance(from: position, to: c)
            return NearbyBuilding(id: site.id, name: site.name, displayName: site.name, heightM: site.heightM,
                                  levels: Int(site.heightM / 3), center: c, distanceM: d.rounded(),
                                  bearingDeg: Geo.bearing(from: position, to: c), band: DistanceBand(meters: d))
        }
        .filter { $0.distanceM <= (radiusM ?? 3000) }
        .prefix(limit ?? 40)

        let ships = Self.routes.map { route in
            let (p, course) = state(of: route, at: now)
            let d = Geo.distance(from: position, to: p)
            return NearbyShip(mmsi: route.mmsi, name: route.name, shipType: route.shipType,
                              category: Self.category(route.shipType), destination: route.destination,
                              sogKnots: route.knots, cogDeg: course, headingDeg: course, position: p,
                              distanceM: d.rounded(), bearingDeg: Geo.bearing(from: position, to: p),
                              band: DistanceBand(meters: d), ageSeconds: 0)
        }
        .filter { $0.distanceM <= (shipRadiusM ?? 3 * Geo.metersPerMile * 2) }
        .sorted { $0.distanceM < $1.distanceM }

        return NearbyResponse(buildings: Array(buildings), ships: ships)
    }

    /// Ranks sites and ships by how far their edges are from the tapped heading,
    /// in units of heading uncertainty, the way the server's fan of rays does.
    public func identify(_ body: IdentifyRequest) async throws -> IdentifyResponse {
        let observer = LatLon(lat: body.lat, lon: body.lon)
        let sigma = body.headingSigmaDeg ?? 6
        let layers = body.include ?? [.buildings, .ships]

        func score(bearing: Double, halfWidth: Double) -> (offset: Double, weight: Double) {
            let offset = Geo.angleDiff(bearing, body.headingDeg)
            let outside = max(0, abs(offset) - halfWidth)
            return (offset, exp(-0.5 * pow(outside / sigma, 2)))
        }

        var buildings: [BuildingHit] = []
        if layers.contains(.buildings) {
            let scored = Self.sites.map { site -> (Site, LatLon, Double, Double, Double) in
                let c = center(of: site)
                let d = Geo.distance(from: observer, to: c)
                let s = score(bearing: Geo.bearing(from: observer, to: c), halfWidth: Geo.deg(atan2(site.widthM / 2, d)))
                return (site, c, d, s.offset, s.weight)
            }
            .filter { $0.4 > 0.05 }
            let total = scored.reduce(0) { $0 + $1.4 }
            buildings = scored.sorted { $0.4 > $1.4 }.prefix(3).map { site, c, d, offset, w in
                BuildingHit(id: site.id, name: site.name, displayName: site.name, nameSource: "demo",
                            heightM: site.heightM, levels: Int(site.heightM / 3), source: "Demo city",
                            center: c, distanceM: d.rounded(), band: DistanceBand(meters: d),
                            offsetDeg: (offset * 10).rounded() / 10, confidence: ((w / total) * 100).rounded() / 100)
            }
        }

        var ships: [ShipHit] = []
        if layers.contains(.ships) {
            let now = Date()
            let scored = Self.routes.map { route -> (Route, LatLon, Double, Double, Double, Double) in
                let (p, course) = state(of: route, at: now)
                let b = Geo.bearing(from: observer, to: p)
                let s = score(bearing: b, halfWidth: 0)
                return (route, p, course, b, s.offset, s.weight)
            }
            .filter { $0.5 > 0.05 }
            let total = scored.reduce(0) { $0 + $1.5 }
            ships = scored.sorted { $0.5 > $1.5 }.prefix(3).map { route, p, course, b, offset, w in
                let d = Geo.distance(from: observer, to: p)
                return ShipHit(mmsi: route.mmsi, name: route.name, shipType: route.shipType, category: Self.category(route.shipType),
                               destination: route.destination, sogKnots: route.knots, cogDeg: course, position: p,
                               distanceM: d.rounded(), bearingDeg: b, band: DistanceBand(meters: d),
                               offsetDeg: (offset * 10).rounded() / 10, confidence: ((w / total) * 100).rounded() / 100, ageSeconds: 0)
            }
        }
        return IdentifyResponse(buildings: buildings, ships: ships)
    }

    public func calibrate(_ body: CalibrateRequest) async throws -> CalibrateResponse {
        guard let site = Self.sites.first(where: { $0.id == body.buildingId }) else { throw SpectaviError.notFound }
        let trueBearing = Geo.bearing(from: LatLon(lat: body.lat, lon: body.lon), to: center(of: site))
        return CalibrateResponse(trueBearingDeg: trueBearing,
                                 offsetDeg: HeadingCalibration.offset(trueBearingDeg: trueBearing, measuredDeg: body.measuredHeadingDeg))
    }

    /// A square footprint, turned to face the anchor so it reads well on camera.
    public func building(id: String) async throws -> BuildingDetail {
        guard let site = Self.sites.first(where: { $0.id == id }) else { throw SpectaviError.notFound }
        let c = center(of: site)
        let half = site.widthM / 2 * 2.0.squareRoot()
        let corners = [45.0, 135, 225, 315].map { Geo.destination(from: c, bearing: site.bearing + $0, meters: half) }
        return BuildingDetail(id: site.id, name: site.name, heightM: site.heightM, levels: Int(site.heightM / 3),
                              source: "Demo city", footprint: corners)
    }

    static func category(_ type: Int) -> String {
        switch type {
        case 60...69: "Passenger ship"
        case 70...79: "Cargo ship"
        case 52: "Tug"
        case 36: "Sailing vessel"
        default: "Vessel"
        }
    }
}
