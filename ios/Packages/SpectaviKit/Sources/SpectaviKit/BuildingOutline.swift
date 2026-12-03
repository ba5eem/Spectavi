import Foundation

/// A building's footprint and details, as served by `GET /buildings/:id`.
public struct BuildingDetail: Decodable, Sendable {
    public var id: String
    public var name: String?
    public var heightM: Double?
    public var levels: Int?
    public var source: String?
    public var geometry: GeoJSONGeometry

    enum CodingKeys: String, CodingKey {
        case id, name, levels, source, geometry
        case heightM = "height_m"
    }

    /// The building as a wireframe-ready outline. Height falls back to floors,
    /// then to a typical low-rise height.
    public var outline: BuildingOutline {
        BuildingOutline(rings: geometry.outerRings, heightM: heightM ?? levels.map { Double($0) * 3 } ?? 10)
    }
}

/// The subset of GeoJSON the server returns for footprints: Polygon or MultiPolygon.
public struct GeoJSONGeometry: Decodable, Sendable {
    public var type: String
    /// Polygons, each a list of rings, each a list of `[lon, lat]`.
    public var polygons: [[[[Double]]]]

    enum CodingKeys: String, CodingKey { case type, coordinates }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(String.self, forKey: .type)
        switch type {
        case "MultiPolygon": polygons = try c.decode([[[[Double]]]].self, forKey: .coordinates)
        case "Polygon": polygons = [try c.decode([[[Double]]].self, forKey: .coordinates)]
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "Unsupported geometry \(type)")
        }
    }

    /// The outer ring of each polygon (holes are not drawn), without the closing repeat.
    public var outerRings: [[LatLon]] {
        polygons.compactMap { rings in
            guard var ring = rings.first?.compactMap({ $0.count >= 2 ? LatLon(lat: $0[1], lon: $0[0]) : nil }) else { return nil }
            if ring.count > 1, ring.first == ring.last { ring.removeLast() }
            return ring.count >= 3 ? ring : nil
        }
    }
}

/// A footprint extruded to the building's height, drawn as a wireframe on the
/// camera view when the user selects a building: the base and roof outlines,
/// a few floor lines between them, and the vertical corners.
public struct BuildingOutline: Equatable, Sendable {
    public typealias Segment = (CameraSpace.Vector, CameraSpace.Vector)

    public var rings: [[LatLon]]
    public var heightM: Double

    public init(rings: [[LatLon]], heightM: Double) {
        self.rings = rings
        self.heightM = heightM
    }

    /// Footprint centroid (vertex average), good enough to measure distance to.
    public var center: LatLon? {
        let all = rings.flatMap { $0 }
        guard !all.isEmpty else { return nil }
        return LatLon(lat: all.map(\.lat).reduce(0, +) / Double(all.count),
                      lon: all.map(\.lon).reduce(0, +) / Double(all.count))
    }

    /// Wireframe edges in the AR frame (see `CameraSpace`).
    ///
    /// - Parameters:
    ///   - floorLines: horizontal lines between base and roof, for the grid look.
    ///   - maxVertices: rings with more vertices (round towers) are thinned to this many.
    public func segments(
        from observer: LatLon,
        eyeHeightM: Double,
        calibrationDeg: Double = 0,
        floorLines: Int = 3,
        maxVertices: Int = 48
    ) -> [Segment] {
        var result: [Segment] = []
        let levels = (0...(floorLines + 1)).map { heightM * Double($0) / Double(floorLines + 1) }

        for ring in rings {
            let corners = Self.thin(ring, to: maxVertices)
            let points = levels.map { h in
                corners.map {
                    CameraSpace.offset(from: observer, to: $0, targetHeightM: h, eyeHeightM: eyeHeightM, calibrationDeg: calibrationDeg)
                }
            }
            // Horizontal rings: base, floor lines, roof.
            for level in points {
                for i in level.indices { result.append((level[i], level[(i + 1) % level.count])) }
            }
            // Verticals at the sharpest corners only, so a round tower is not a solid fill of lines.
            let base = points[0], roof = points[points.count - 1]
            for i in Self.cornerIndices(corners, limit: 12) { result.append((base[i], roof[i])) }
        }
        return result
    }

    static func thin(_ ring: [LatLon], to maxCount: Int) -> [LatLon] {
        guard ring.count > maxCount else { return ring }
        let step = Double(ring.count) / Double(maxCount)
        return (0..<maxCount).map { ring[Int(Double($0) * step)] }
    }

    /// Indices of the vertices with the largest change in direction, at most `limit`.
    static func cornerIndices(_ ring: [LatLon], limit: Int) -> [Int] {
        let n = ring.count
        guard n > limit else { return Array(0..<n) }
        let turns = (0..<n).map { i -> (Int, Double) in
            let a = Geo.bearing(from: ring[(i + n - 1) % n], to: ring[i])
            let b = Geo.bearing(from: ring[i], to: ring[(i + 1) % n])
            return (i, abs(Geo.angleDiff(b, a)))
        }
        return turns.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0).sorted()
    }
}
