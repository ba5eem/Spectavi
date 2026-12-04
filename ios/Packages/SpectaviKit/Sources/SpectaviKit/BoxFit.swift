import Foundation

/// A box standing upright in the AR frame (+y up), turned about the vertical.
public struct OrientedBox: Equatable, Sendable {
    public var center: CameraSpace.Vector
    /// Width (local x), height (y) and depth (local z), metres.
    public var size: CameraSpace.Vector
    /// Rotation about +y, radians. At 0 the box's front faces +z, towards a camera looking down -z.
    public var yaw: Double

    public init(center: CameraSpace.Vector, size: CameraSpace.Vector, yaw: Double) {
        self.center = center
        self.size = size
        self.yaw = yaw
    }

    /// "2.1 × 0.9 × 0.8 m" (width × depth × height).
    public var dimensions: String {
        String(format: "%.1f × %.1f × %.1f m", size.x, size.z, size.y)
    }
}

/// Fits a box around a real object (a sofa, a chair, a car) from what one
/// phone camera can see, with no LiDAR needed.
///
/// Inputs come from three sources the app already has:
/// - the object's silhouette from Vision, turned into a front rectangle by
///   casting rays through its corners to the depth of the tapped surface;
/// - ARKit's sparse feature points that fall inside that silhouette, which
///   are what reveal how deep the object is;
/// - the floor plane, if ARKit has found one, so the box sits on the ground.
///
/// Everything is measured in the camera's horizontal frame: `right` across the
/// view, `forward` into it, and `y` up.
public enum BoxFit {
    public struct FrontRect: Sendable {
        /// Left and right edges along the camera's right axis, metres from the camera.
        public var minRight: Double, maxRight: Double
        /// Bottom and top heights in the AR frame.
        public var minY: Double, maxY: Double
        /// Distance along the camera's forward axis to the tapped surface.
        public var depth: Double

        public init(minRight: Double, maxRight: Double, minY: Double, maxY: Double, depth: Double) {
            self.minRight = minRight
            self.maxRight = maxRight
            self.minY = minY
            self.maxY = maxY
            self.depth = depth
        }
    }

    /// - Parameters:
    ///   - camera: camera position in the AR frame.
    ///   - forward: camera viewing direction (any length; only its horizontal part is used).
    ///   - front: the silhouette rectangle at the tapped depth.
    ///   - points: feature points in the AR frame believed to lie on the object.
    ///   - floorY: height of the floor plane under the object, if known.
    public static func fit(
        camera: CameraSpace.Vector,
        forward: CameraSpace.Vector,
        front: FrontRect,
        points: [CameraSpace.Vector],
        floorY: Double?
    ) -> OrientedBox {
        let flat = (forward.x * forward.x + forward.z * forward.z).squareRoot()
        let fwd = flat > 1e-6 ? CameraSpace.Vector(forward.x / flat, 0, forward.z / flat) : CameraSpace.Vector(0, 0, -1)
        let right = CameraSpace.Vector(-fwd.z, 0, fwd.x)

        var minR = front.minRight, maxR = front.maxRight
        var minY = front.minY, maxY = front.maxY
        let width = maxR - minR
        var near = front.depth
        var far = front.depth + min(max(width * 0.6, 0.3), 1.2) // a guess, refined below

        // Feature points: keep the middle 80% to shrug off strays from the wall behind.
        let local = points.map { p -> (r: Double, y: Double, f: Double) in
            let d = p - camera
            return ((d * right).sum(), p.y, (d * fwd).sum())
        }
        if local.count >= 8 {
            let fs = local.map(\.f).sorted(), rs = local.map(\.r).sorted(), ys = local.map(\.y).sorted()
            near = min(near, percentile(fs, 0.1))
            far = max(near + 0.15, percentile(fs, 0.9))
            minR = min(minR, percentile(rs, 0.1)); maxR = max(maxR, percentile(rs, 0.9))
            minY = min(minY, percentile(ys, 0.1)); maxY = max(maxY, percentile(ys, 0.9))
        }
        if let floorY, floorY < minY, minY - floorY < 1.0 { minY = floorY } // rest it on the floor

        let midR = (minR + maxR) / 2, midF = (near + far) / 2
        var center = camera + right * midR + fwd * midF
        center.y = (minY + maxY) / 2
        return OrientedBox(
            center: center,
            size: CameraSpace.Vector(maxR - minR, maxY - minY, far - near),
            yaw: atan2(-fwd.x, -fwd.z))
    }

    static func percentile(_ sorted: [Double], _ q: Double) -> Double {
        sorted[min(sorted.count - 1, max(0, Int((Double(sorted.count - 1) * q).rounded())))]
    }

    /// The 12 edges plus a grid on every face, about `spacing` metres apart,
    /// as segments in the box's own frame (centred on the origin, unrotated).
    public static func gridSegments(size: CameraSpace.Vector, spacing: Double = 0.25, maxDivisions: Int = 6) -> [(CameraSpace.Vector, CameraSpace.Vector)] {
        let h = size / 2
        func divisions(_ length: Double) -> Int { min(maxDivisions, max(1, Int((length / spacing).rounded()))) }
        let n = (x: divisions(size.x), y: divisions(size.y), z: divisions(size.z))
        var lines: [(CameraSpace.Vector, CameraSpace.Vector)] = []

        // Lines parallel to each axis, at every grid step on the faces that contain them.
        func addLines(along axis: Int, steps a: Int, _ b: Int) {
            let others = [0, 1, 2].filter { $0 != axis }
            for i in 0...a {
                for j in 0...b {
                    let onSurface = i == 0 || i == a || j == 0 || j == b
                    guard onSurface else { continue }
                    var p = CameraSpace.Vector(0, 0, 0), q = CameraSpace.Vector(0, 0, 0)
                    p[axis] = -h[axis]; q[axis] = h[axis]
                    let u = -h[others[0]] + size[others[0]] * Double(i) / Double(a)
                    let v = -h[others[1]] + size[others[1]] * Double(j) / Double(b)
                    p[others[0]] = u; q[others[0]] = u
                    p[others[1]] = v; q[others[1]] = v
                    lines.append((p, q))
                }
            }
        }
        addLines(along: 0, steps: n.y, n.z)
        addLines(along: 1, steps: n.x, n.z)
        addLines(along: 2, steps: n.x, n.y)
        return lines
    }
}
