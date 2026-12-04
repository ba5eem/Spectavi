import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Sends one HTTP request. `URLSession` is the real implementation; tests
/// substitute a fake so the client can be checked without a network.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPTransport {
    public func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await data(for: request)
    }
}

public enum SpectaviError: LocalizedError, Equatable {
    case invalidServerURL(String)
    case http(status: Int, message: String?)
    case notFound

    public var errorDescription: String? {
        switch self {
        case .invalidServerURL(let s): "“\(s)” is not a server address."
        case .http(let status, let message): message.map { "Server error \(status): \($0)" } ?? "Server error \(status)."
        case .notFound: "Not found on the server."
        }
    }
}

/// Typed client for the Spectavi server API.
public struct SpectaviClient: Sendable {
    public let baseURL: URL
    private let transport: HTTPTransport
    private let timeout: TimeInterval

    public init(baseURL: URL, transport: HTTPTransport = URLSession.shared, timeout: TimeInterval = 10) {
        self.baseURL = baseURL
        self.transport = transport
        self.timeout = timeout
    }

    /// Accepts what a person would type: `192.168.1.20:3000`, `my-mac.local:3000`,
    /// or `https://abc.trycloudflare.com`. Local addresses default to http,
    /// everything else to https.
    public static func serverURL(from input: String) throws -> URL {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        guard !text.isEmpty, !text.contains(" ") else { throw SpectaviError.invalidServerURL(input) }
        if !text.contains("://") {
            text = (isLocal(text) ? "http://" : "https://") + text
        }
        guard let url = URL(string: text), let scheme = url.scheme, ["http", "https"].contains(scheme), url.host != nil else {
            throw SpectaviError.invalidServerURL(input)
        }
        return url
    }

    static func isLocal(_ hostAndPort: String) -> Bool {
        let host = hostAndPort.split(separator: ":").first.map(String.init) ?? hostAndPort
        if host == "localhost" || host.hasSuffix(".local") { return true }
        let octets = host.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4, host.split(separator: ".").count == 4 else { return false }
        switch (octets[0], octets[1]) {
        case (10, _), (127, _), (192, 168), (169, 254): return true
        case (172, 16...31), (100, 64...127): return true // private, and Tailscale's CGNAT range
        default: return false
        }
    }

    // MARK: Endpoints

    public func health() async throws -> Bool {
        struct Health: Decodable { var ok: Bool }
        let h: Health = try await get("health")
        return h.ok
    }

    public func nearby(at p: LatLon, radiusM: Double? = nil, shipRadiusM: Double? = nil, limit: Int? = nil) async throws -> NearbyResponse {
        var query = [URLQueryItem(name: "lat", value: "\(p.lat)"), URLQueryItem(name: "lon", value: "\(p.lon)")]
        if let radiusM { query.append(URLQueryItem(name: "radiusM", value: "\(Int(radiusM))")) }
        if let shipRadiusM { query.append(URLQueryItem(name: "shipRadiusM", value: "\(Int(shipRadiusM))")) }
        if let limit { query.append(URLQueryItem(name: "limit", value: "\(limit)")) }
        return try await get("nearby", query: query)
    }

    public func identify(_ body: IdentifyRequest) async throws -> IdentifyResponse {
        try await post("identify", body: body)
    }

    /// Footprint and details for one building, used to outline it on the camera view.
    public func building(id: String) async throws -> BuildingDetail {
        try await get("buildings/\(id)")
    }

    public func calibrate(_ body: CalibrateRequest) async throws -> CalibrateResponse {
        try await post("calibrate", body: body)
    }

    // MARK: Plumbing

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!, timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return try await run(request)
    }

    private func post<B: Encodable, T: Decodable>(_ path: String, body: B) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path), timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(body)
        return try await run(request)
    }

    private func run<T: Decodable>(_ request: URLRequest) async throws -> T {
        let (data, response) = try await transport.send(request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            if status == 404 { throw SpectaviError.notFound }
            let msg = try? JSONDecoder().decode(ServerMessage.self, from: data)
            throw SpectaviError.http(status: status, message: msg?.message ?? msg?.error)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

/// Fastify's error body: `{ statusCode, error, message }`, or the app's `{ error }`.
private struct ServerMessage: Decodable {
    var message: String?
    var error: String?
}
