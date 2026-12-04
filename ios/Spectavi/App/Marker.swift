import CoreGraphics
import SpectaviKit

/// Something drawn on the camera view: a named building or a ship.
struct Marker: Identifiable, Hashable {
    enum Kind: Hashable {
        case building(NearbyBuilding)
        case ship(NearbyShip)
    }

    let id: String
    let kind: Kind
    let title: String
    /// Where it is now (ships are dead-reckoned between refreshes).
    let position: LatLon
    /// Height of the point to mark: the roof of a building, the bridge of a ship.
    let heightM: Double
    let distanceM: Double
    var band: DistanceBand { DistanceBand(meters: distanceM) }

    var symbol: String {
        switch kind {
        case .building: "building.2.fill"
        case .ship: "ferry.fill"
        }
    }
}

/// A marker after projection onto the screen.
struct ScreenMarker: Identifiable {
    let marker: Marker
    /// Where the object is on screen, in points.
    let point: CGPoint
    /// How far the label is raised above the object to avoid other labels.
    let lift: CGFloat

    var id: String { marker.id }
}

/// One edge of a selected building's wireframe, on screen.
struct ScreenSegment {
    let from: CGPoint
    let to: CGPoint
}
