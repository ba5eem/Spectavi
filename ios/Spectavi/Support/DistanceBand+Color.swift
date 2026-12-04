import SpectaviKit
import SwiftUI

extension DistanceBand {
    /// Red, yellow and green by distance, as on a ship's range display.
    var color: Color {
        switch self {
        case .red: Color(red: 1.0, green: 0.27, blue: 0.23)
        case .yellow: Color(red: 1.0, green: 0.84, blue: 0.04)
        case .green: Color(red: 0.2, green: 0.84, blue: 0.29)
        case .grey: Color(white: 0.6)
        }
    }
}

extension Double {
    /// "NE", "SSW" and so on, for a bearing in degrees.
    var compassPoint: String {
        let points = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        return points[Int((Geo.normalize(self) / 22.5).rounded()) % 16]
    }
}
