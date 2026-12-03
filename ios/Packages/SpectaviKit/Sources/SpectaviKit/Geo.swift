import Foundation

/// A WGS84 position. Codable as `{ "lat": …, "lon": … }`, the server's shape.
public struct LatLon: Codable, Hashable, Sendable {
    public var lat: Double
    public var lon: Double

    public init(lat: Double, lon: Double) {
        self.lat = lat
        self.lon = lon
    }
}

/// Spherical-earth helpers, mirroring `server/src/geo.ts` so the phone and the
/// server agree on every bearing and distance.
public enum Geo {
    public static let earthRadiusM = 6_371_008.8
    public static let metersPerMile = 1609.344
    /// Standard atmospheric refraction coefficient.
    static let refraction = 0.13

    @inlinable static func rad(_ d: Double) -> Double { d * .pi / 180 }
    @inlinable static func deg(_ r: Double) -> Double { r * 180 / .pi }

    /// Any angle to [0, 360).
    public static func normalize(_ degrees: Double) -> Double {
        let d = degrees.truncatingRemainder(dividingBy: 360)
        return d < 0 ? d + 360 : d
    }

    /// Smallest signed difference `a - b`, in (-180, 180].
    public static func angleDiff(_ a: Double, _ b: Double) -> Double {
        let d = normalize(a - b)
        return d > 180 ? d - 360 : d
    }

    /// Initial great-circle bearing from `p` to `q`, degrees clockwise from true north.
    public static func bearing(from p: LatLon, to q: LatLon) -> Double {
        let φ1 = rad(p.lat), φ2 = rad(q.lat), Δλ = rad(q.lon - p.lon)
        let y = sin(Δλ) * cos(φ2)
        let x = cos(φ1) * sin(φ2) - sin(φ1) * cos(φ2) * cos(Δλ)
        return normalize(deg(atan2(y, x)))
    }

    /// Great-circle distance in metres.
    public static func distance(from p: LatLon, to q: LatLon) -> Double {
        let φ1 = rad(p.lat), φ2 = rad(q.lat)
        let Δφ = φ2 - φ1, Δλ = rad(q.lon - p.lon)
        let a = pow(sin(Δφ / 2), 2) + cos(φ1) * cos(φ2) * pow(sin(Δλ / 2), 2)
        return 2 * earthRadiusM * asin(min(1, a.squareRoot()))
    }

    /// The point reached by travelling `meters` from `p` on `bearing`.
    public static func destination(from p: LatLon, bearing: Double, meters: Double) -> LatLon {
        let δ = meters / earthRadiusM, θ = rad(bearing)
        let φ1 = rad(p.lat), λ1 = rad(p.lon)
        let φ2 = asin(sin(φ1) * cos(δ) + cos(φ1) * sin(δ) * cos(θ))
        let λ2 = λ1 + atan2(sin(θ) * sin(δ) * cos(φ1), cos(δ) - sin(φ1) * sin(φ2))
        let lon = (deg(λ2) + 540).truncatingRemainder(dividingBy: 360) - 180
        return LatLon(lat: deg(φ2), lon: lon)
    }

    /// How far the earth's surface (with refraction) drops below a flat plane at `meters`.
    public static func curvatureDrop(atDistance meters: Double) -> Double {
        (1 - refraction) * meters * meters / (2 * earthRadiusM)
    }

    /// Where a ship that has held its speed and course would be after `seconds`.
    /// Ships update every few seconds to minutes; this keeps markers moving
    /// smoothly between refreshes.
    public static func deadReckon(_ p: LatLon, speedKnots: Double?, courseDeg: Double?, seconds: Double) -> LatLon {
        guard let sog = speedKnots, let cog = courseDeg, sog > 0.3, seconds > 0 else { return p }
        let meters = sog * 1852 / 3600 * min(seconds, 600)
        return destination(from: p, bearing: cog, meters: meters)
    }
}

/// Distance colour bands, matching the server: red under 1 mile, yellow 1 to 2, green 2 to 3.
public enum DistanceBand: String, Codable, Sendable, CaseIterable {
    case red, yellow, green, grey

    public init(meters: Double) {
        switch meters / Geo.metersPerMile {
        case ..<1: self = .red
        case ..<2: self = .yellow
        case ..<3: self = .green
        default: self = .grey
        }
    }

    public var legend: String {
        switch self {
        case .red: "Under 1 mi"
        case .yellow: "1 to 2 mi"
        case .green: "2 to 3 mi"
        case .grey: "Over 3 mi"
        }
    }
}

public enum DistanceFormat {
    /// "350 m" under a quarter mile, then "0.8 mi", "2.4 mi".
    public static func short(_ meters: Double) -> String {
        if meters < 400 { return "\(Int((meters / 10).rounded()) * 10) m" }
        let miles = meters / Geo.metersPerMile
        return miles < 10 ? String(format: "%.1f mi", miles) : "\(Int(miles.rounded())) mi"
    }
}
