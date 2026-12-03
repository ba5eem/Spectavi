import CoreLocation
import Foundation
import Observation
import SpectaviKit

/// What the camera view can do for the model. Implemented by the AR view's
/// coordinator so the model never touches ARKit directly.
@MainActor
protocol CameraControl: AnyObject {
    /// Direction of the crosshair (screen centre) in the AR frame.
    func centerDirection() -> CameraSpace.Vector?
    /// Restart tracking, which also resets ARKit's idea of north.
    func restart()
}

/// App state: settings, live sensor data, server data and what is on screen.
@MainActor
@Observable
final class AppModel {
    // MARK: Settings (persisted)

    var serverAddress: String {
        didSet { defaults.set(serverAddress, forKey: Keys.server); connection = .unknown }
    }
    var floor: Int {
        didSet { defaults.set(floor, forKey: Keys.floor) }
    }
    var showBuildings: Bool {
        didSet { defaults.set(showBuildings, forKey: Keys.showBuildings) }
    }
    var showShips: Bool {
        didSet { defaults.set(showShips, forKey: Keys.showShips) }
    }

    var eyeHeightM: Double { EyeHeight.meters(floor: floor) }

    // MARK: Live state

    enum Connection: Equatable {
        case unknown, ok
        case failed(String)
    }

    enum LocationStatus: Equatable {
        case waiting, denied, ok
    }

    private(set) var location: CLLocation?
    private(set) var locationStatus = LocationStatus.waiting
    private(set) var compassAccuracyDeg: Double?
    private(set) var nearby = NearbyResponse()
    private(set) var connection = Connection.unknown
    private(set) var calibration: HeadingCalibration?
    var trackingMessage: String?

    /// Markers projected onto the screen, refreshed by the camera view every frame.
    var screenMarkers: [ScreenMarker] = []

    /// The building the user selected, outlined on the camera view.
    private(set) var highlight: Highlight?
    /// The outline's edges on screen, refreshed by the camera view every frame.
    var outlineSegments: [ScreenSegment] = []

    // MARK: Presentation

    var isShowingSettings = false
    var isPickingLandmark = false
    var selectedMarker: Marker? {
        didSet {
            if case .building(let b)? = selectedMarker?.kind { highlightBuilding(id: b.id) }
        }
    }
    var tap: TapResult?
    /// Set while the user is aiming the crosshair at a landmark to calibrate.
    var aimingAt: NearbyBuilding?
    var calibrationError: String?

    // MARK: Collaborators

    @ObservationIgnored weak var camera: CameraControl?
    private let defaults = UserDefaults.standard
    private let locationService = LocationService()
    @ObservationIgnored private var fetchedAt = Date.distantPast
    @ObservationIgnored private var fetchedFrom: CLLocation?
    @ObservationIgnored private var isFetching = false
    @ObservationIgnored private var outlines: [String: BuildingOutline] = [:]
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    private enum Keys {
        static let server = "serverAddress"
        static let floor = "floor"
        static let showBuildings = "showBuildings"
        static let showShips = "showShips"
    }

    init() {
        let defaults = UserDefaults.standard
        let bundled = Bundle.main.object(forInfoDictionaryKey: "SpectaviServerURL") as? String ?? ""
        serverAddress = defaults.string(forKey: Keys.server) ?? bundled
        floor = max(defaults.integer(forKey: Keys.floor), 1)
        showBuildings = defaults.object(forKey: Keys.showBuildings) as? Bool ?? true
        showShips = defaults.object(forKey: Keys.showShips) as? Bool ?? true
    }

    var client: SpectaviClient? {
        (try? SpectaviClient.serverURL(from: serverAddress)).map { SpectaviClient(baseURL: $0) }
    }

    var position: LatLon? {
        location.map { LatLon(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
    }

    var headingSigmaDeg: Double {
        HeadingCalibration.headingSigma(calibrated: calibration != nil, compassAccuracyDeg: compassAccuracyDeg)
    }

    // MARK: Lifecycle

    func start() {
        guard refreshTask == nil else { return }
        if client == nil { isShowingSettings = true }

        locationService.onLocation = { [weak self] location in self?.didUpdate(location) }
        locationService.onHeadingAccuracy = { [weak self] accuracy in self?.compassAccuracyDeg = accuracy }
        locationService.onAuthorization = { [weak self] status in self?.didChangeAuthorization(status) }
        locationService.start()

        // Ships move, so refresh on a timer as well as when the user moves.
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshNearby()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private func didChangeAuthorization(_ status: CLAuthorizationStatus) {
        switch status {
        case .denied, .restricted: locationStatus = .denied
        case .authorizedAlways, .authorizedWhenInUse: locationStatus = location == nil ? .waiting : .ok
        default: locationStatus = .waiting
        }
    }

    private func didUpdate(_ newLocation: CLLocation) {
        location = newLocation
        locationStatus = .ok
        if let from = fetchedFrom, newLocation.distance(from: from) < 75 { return }
        Task { await refreshNearby() }
    }

    func refreshNearby() async {
        guard let client, let location, let position, !isFetching else { return }
        isFetching = true
        defer { isFetching = false }
        do {
            nearby = try await client.nearby(at: position, radiusM: 2000, limit: 40)
            fetchedAt = .now
            fetchedFrom = location
            connection = .ok
        } catch {
            connection = .failed(error.localizedDescription)
        }
    }

    func testConnection() async {
        guard let client else {
            connection = .failed("Enter a server address.")
            return
        }
        do {
            connection = try await client.health() ? .ok : .failed("The server is up but its database is not.")
            await refreshNearby()
        } catch {
            connection = .failed(error.localizedDescription)
        }
    }

    // MARK: Markers

    /// Markers to draw right now, with ships moved along their course since the last fetch.
    func markers(at now: Date = .now) -> [Marker] {
        guard let observer = position else { return [] }
        var result: [Marker] = []
        if showBuildings {
            for b in nearby.buildings {
                result.append(Marker(
                    id: "b:\(b.id)", kind: .building(b), title: b.displayName, position: b.center,
                    heightM: b.heightM ?? b.levels.map { Double($0) * 3 } ?? 10,
                    distanceM: Geo.distance(from: observer, to: b.center)))
            }
        }
        if showShips {
            let elapsed = now.timeIntervalSince(fetchedAt)
            for s in nearby.ships {
                let p = Geo.deadReckon(s.position, speedKnots: s.sogKnots, courseDeg: s.cogDeg,
                                       seconds: Double(s.ageSeconds) + elapsed)
                result.append(Marker(
                    id: "s:\(s.mmsi)", kind: .ship(s), title: s.displayName, position: p,
                    heightM: 8, distanceM: Geo.distance(from: observer, to: p)))
            }
        }
        return result
    }

    // MARK: Tapping the camera view

    struct TapResult: Identifiable {
        let id = UUID()
        /// Uncorrected AR bearing of the tap, kept so a result can be used to calibrate.
        let rawBearingDeg: Double
        var response: IdentifyResponse?
        var error: String?
    }

    /// The user tapped empty camera view. `direction` is the tap's ray in the AR frame.
    func identify(direction: CameraSpace.Vector) {
        guard let client, let position else {
            tap = TapResult(rawBearingDeg: 0, error: client == nil ? "Set a server address first." : "Waiting for your location.")
            return
        }
        let raw = CameraSpace.rawBearing(of: direction)
        let (heading, pitch) = CameraSpace.heading(of: direction, calibrationDeg: calibration?.offsetDeg ?? 0)
        var include: [IdentifyRequest.Layer] = []
        if showBuildings { include.append(.buildings) }
        if showShips { include.append(.ships) }
        let request = IdentifyRequest(
            position: position, headingDeg: heading, pitchDeg: pitch,
            headingSigmaDeg: headingSigmaDeg, eyeHeightM: eyeHeightM, include: include)

        let pending = TapResult(rawBearingDeg: raw)
        tap = pending
        Task {
            var done = pending
            do { done.response = try await client.identify(request) } catch { done.error = error.localizedDescription }
            guard tap?.id == pending.id else { return } // the sheet was dismissed or replaced
            tap = done
            if let best = done.response?.buildings.first { highlightBuilding(id: best.id) }
        }
    }

    // MARK: Highlighting a building

    struct Highlight: Equatable {
        let buildingId: String
        /// Nil until the footprint arrives from the server.
        var outline: BuildingOutline?
    }

    /// Outline a building on the camera view. Footprints are cached for the session.
    func highlightBuilding(id: String) {
        guard highlight?.buildingId != id else { return }
        highlight = Highlight(buildingId: id, outline: outlines[id])
        outlineSegments = []
        guard outlines[id] == nil, let client else { return }
        Task {
            guard let outline = try? await client.building(id: id).outline else { return }
            outlines[id] = outline
            if highlight?.buildingId == id { highlight?.outline = outline }
        }
    }

    func clearHighlight() {
        highlight = nil
        outlineSegments = []
    }

    // MARK: Calibration

    /// Start aiming the crosshair at a known landmark.
    func beginCalibration(on building: NearbyBuilding) {
        selectedMarker = nil
        isPickingLandmark = false
        calibrationError = nil
        aimingAt = building
    }

    /// The landmark is in the crosshair: measure the heading and ask the server for the offset.
    func finishCalibration() async {
        guard let building = aimingAt, let direction = camera?.centerDirection() else { return }
        await calibrate(buildingId: building.id, name: building.displayName, measuredDeg: CameraSpace.rawBearing(of: direction))
        if calibrationError == nil { aimingAt = nil }
    }

    /// Calibrate from an identify result the user confirmed: "this is the one I tapped".
    func calibrate(from tap: TapResult, building: BuildingHit) async {
        await calibrate(buildingId: building.id, name: building.displayName, measuredDeg: tap.rawBearingDeg)
        if calibrationError == nil { self.tap = nil }
    }

    private func calibrate(buildingId: String, name: String, measuredDeg: Double) async {
        guard let client, let position else { return }
        do {
            let r = try await client.calibrate(CalibrateRequest(position: position, buildingId: buildingId, measuredHeadingDeg: measuredDeg))
            calibration = HeadingCalibration(offsetDeg: r.offsetDeg, landmarkName: name)
            calibrationError = nil
        } catch {
            calibrationError = error.localizedDescription
        }
    }

    /// ARKit restarted tracking, so its north may have moved: the old offset no longer applies.
    func trackingDidReset() {
        if calibration != nil { calibration = nil }
    }

    func resetCalibration() {
        calibration = nil
        camera?.restart()
    }
}
