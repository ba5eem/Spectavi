import Foundation

/// Converts between the world (latitude, longitude, bearings) and the AR
/// session's local frame.
///
/// The app runs ARKit with `worldAlignment = .gravityAndHeading`, so the AR
/// frame is: +x east, +y up, -z true north, in metres. ARKit takes its north
/// from the compass once, when the session starts, so it can be off by several
/// degrees. `calibrationDeg` is that error, measured by tapping a known
/// landmark: true bearing = AR bearing + calibrationDeg.
public enum CameraSpace {
    /// A vector in the AR frame, metres. Mirrors `SIMD3<Float>` without
    /// depending on `simd`, which is not available on Linux.
    public typealias Vector = SIMD3<Double>

    /// Offset from the observer to a target, in the AR frame.
    ///
    /// - Parameters:
    ///   - targetHeightM: height of the point to mark above the ground, such as a roof or a ship's bridge.
    ///   - eyeHeightM: the user's eye height above the ground.
    ///   - calibrationDeg: compass correction, see the type documentation.
    public static func offset(
        from observer: LatLon,
        to target: LatLon,
        targetHeightM: Double,
        eyeHeightM: Double,
        calibrationDeg: Double = 0
    ) -> Vector {
        let d = Geo.distance(from: observer, to: target)
        let arBearing = Geo.rad(Geo.bearing(from: observer, to: target) - calibrationDeg)
        let up = targetHeightM - eyeHeightM - Geo.curvatureDrop(atDistance: d)
        return Vector(d * sin(arBearing), up, -d * cos(arBearing))
    }

    /// Compass bearing and pitch of a direction in the AR frame, with the
    /// calibration applied, ready to send to `/identify`.
    public static func heading(of direction: Vector, calibrationDeg: Double = 0) -> (headingDeg: Double, pitchDeg: Double) {
        let horizontal = (direction.x * direction.x + direction.z * direction.z).squareRoot()
        let arBearing = Geo.deg(atan2(direction.x, -direction.z))
        let pitch = Geo.deg(atan2(direction.y, horizontal))
        return (Geo.normalize(arBearing + calibrationDeg), pitch)
    }

    /// The AR-frame bearing of a direction, with no calibration. This is the
    /// "measured heading" the server's `/calibrate` compares against.
    public static func rawBearing(of direction: Vector) -> Double {
        Geo.normalize(Geo.deg(atan2(direction.x, -direction.z)))
    }
}

/// The compass correction from a one-tap landmark calibration.
public struct HeadingCalibration: Codable, Equatable, Sendable {
    /// Add to an AR bearing to get the true bearing.
    public var offsetDeg: Double
    public var landmarkName: String
    public var date: Date

    public init(offsetDeg: Double, landmarkName: String, date: Date = .now) {
        self.offsetDeg = offsetDeg
        self.landmarkName = landmarkName
        self.date = date
    }

    /// Offset that turns `measuredDeg` into `trueBearingDeg`, in (-180, 180].
    public static func offset(trueBearingDeg: Double, measuredDeg: Double) -> Double {
        Geo.angleDiff(trueBearingDeg, measuredDeg)
    }

    /// One-sigma heading uncertainty to send with a tap. A fresh calibration is
    /// good to about 2 to 3 degrees; a raw compass is 5 to 20.
    public static func headingSigma(calibrated: Bool, compassAccuracyDeg: Double?) -> Double {
        if calibrated { return 3 }
        guard let acc = compassAccuracyDeg, acc > 0 else { return 10 }
        return min(max(acc, 5), 25)
    }
}

/// Eye height from the floor the user is standing on. Floors are about 3 m.
public enum EyeHeight {
    public static func meters(floor: Int) -> Double {
        1.6 + 3.0 * Double(max(floor, 1) - 1)
    }
}
