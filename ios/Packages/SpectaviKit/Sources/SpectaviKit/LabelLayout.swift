import Foundation

/// Keeps marker labels from piling on top of each other.
///
/// Many landmarks share a bearing (a row of towers, a cluster of ferries at the
/// pier). Labels are placed in priority order, nearest first, and any label that
/// would overlap one already placed is lifted until it is clear. The marker dot
/// stays where the object is; only the label moves, joined by a leader line.
public enum LabelLayout {
    public struct Item: Sendable {
        public var id: String
        /// Where the object projects on screen, in points.
        public var x: Double
        public var y: Double
        public var width: Double
        public var height: Double
        /// Lower comes first and keeps its natural place.
        public var priority: Double

        public init(id: String, x: Double, y: Double, width: Double, height: Double, priority: Double) {
            self.id = id
            self.x = x
            self.y = y
            self.width = width
            self.height = height
            self.priority = priority
        }
    }

    /// Returns the vertical lift, in points (0 or positive, upwards), for each item id.
    /// Labels that cannot be cleared within `maxLift` are left out.
    public static func lifts(for items: [Item], gap: Double = 4, maxLift: Double = 240) -> [String: Double] {
        struct Box {
            var minX, maxX, minY, maxY: Double
            func overlaps(_ o: Box, gap: Double) -> Bool {
                minX < o.maxX + gap && o.minX < maxX + gap && minY < o.maxY + gap && o.minY < maxY + gap
            }
        }
        var placed: [Box] = []
        var result: [String: Double] = [:]

        for item in items.sorted(by: { $0.priority < $1.priority }) {
            func box(lift: Double) -> Box {
                Box(minX: item.x - item.width / 2, maxX: item.x + item.width / 2,
                    minY: item.y - item.height - lift, maxY: item.y - lift)
            }
            // Each step moves the label just above whatever it hits, so the lift
            // only grows and the loop ends.
            var lift = 0.0
            while lift <= maxLift, let blocker = placed.first(where: { $0.overlaps(box(lift: lift), gap: gap) }) {
                lift = item.y - blocker.minY + gap
            }
            guard lift <= maxLift else { continue }
            placed.append(box(lift: lift))
            result[item.id] = lift
        }
        return result
    }
}
