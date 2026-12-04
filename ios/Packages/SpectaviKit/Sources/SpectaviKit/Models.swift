import Foundation

// Response shapes of the Spectavi server (`server/src`). Field names match the
// JSON exactly, so the default Codable synthesis is all that is needed.

public struct NearbyBuilding: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var displayName: String
    public var heightM: Double?
    public var levels: Int?
    public var center: LatLon
    public var distanceM: Double
    public var bearingDeg: Double
    public var band: DistanceBand
}

public struct NearbyShip: Codable, Hashable, Sendable, Identifiable {
    public var mmsi: Int
    public var name: String?
    public var shipType: Int?
    public var category: String
    public var destination: String?
    public var sogKnots: Double?
    public var cogDeg: Double?
    public var headingDeg: Double?
    public var position: LatLon
    public var distanceM: Double
    public var bearingDeg: Double
    public var band: DistanceBand
    public var ageSeconds: Int

    public var id: Int { mmsi }
    public var displayName: String { name ?? "MMSI \(mmsi)" }
}

public struct NearbyResponse: Codable, Sendable {
    public var buildings: [NearbyBuilding]
    public var ships: [NearbyShip]

    public init(buildings: [NearbyBuilding] = [], ships: [NearbyShip] = []) {
        self.buildings = buildings
        self.ships = ships
    }
}

public struct IdentifyRequest: Codable, Sendable, Equatable {
    public enum Layer: String, Codable, Sendable { case buildings, ships }

    public var lat: Double
    public var lon: Double
    public var headingDeg: Double
    public var pitchDeg: Double?
    public var headingSigmaDeg: Double?
    public var eyeHeightM: Double?
    public var maxDistanceM: Double?
    public var include: [Layer]?

    public init(
        position: LatLon,
        headingDeg: Double,
        pitchDeg: Double? = nil,
        headingSigmaDeg: Double? = nil,
        eyeHeightM: Double? = nil,
        maxDistanceM: Double? = nil,
        include: [Layer]? = nil
    ) {
        lat = position.lat
        lon = position.lon
        self.headingDeg = headingDeg
        self.pitchDeg = pitchDeg
        self.headingSigmaDeg = headingSigmaDeg
        self.eyeHeightM = eyeHeightM
        self.maxDistanceM = maxDistanceM
        self.include = include
    }
}

public struct BuildingHit: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String?
    public var displayName: String
    public var nameSource: String?
    public var heightM: Double?
    public var levels: Int?
    public var source: String?
    public var center: LatLon
    public var distanceM: Double
    public var band: DistanceBand
    public var offsetDeg: Double
    public var confidence: Double
}

public struct ShipHit: Codable, Hashable, Sendable, Identifiable {
    public var mmsi: Int
    public var name: String?
    public var shipType: Int?
    public var category: String
    public var destination: String?
    public var sogKnots: Double?
    public var cogDeg: Double?
    public var position: LatLon
    public var distanceM: Double
    public var bearingDeg: Double
    public var band: DistanceBand
    public var offsetDeg: Double
    public var confidence: Double
    public var ageSeconds: Int

    public var id: Int { mmsi }
    public var displayName: String { name ?? "MMSI \(mmsi)" }
}

public struct IdentifyResponse: Codable, Sendable {
    public var buildings: [BuildingHit]
    public var ships: [ShipHit]

    /// True when the tap matched nothing at all.
    public var isEmpty: Bool { buildings.isEmpty && ships.isEmpty }
}

public struct CalibrateRequest: Codable, Sendable, Equatable {
    public var lat: Double
    public var lon: Double
    public var buildingId: String
    public var measuredHeadingDeg: Double

    public init(position: LatLon, buildingId: String, measuredHeadingDeg: Double) {
        lat = position.lat
        lon = position.lon
        self.buildingId = buildingId
        self.measuredHeadingDeg = measuredHeadingDeg
    }
}

public struct CalibrateResponse: Codable, Sendable, Equatable {
    public var trueBearingDeg: Double
    public var offsetDeg: Double
}
