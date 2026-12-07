import Foundation

/// Minimal client for a self-hosted Spoolman server (https://github.com/Donkie/Spoolman), REST API v1.
struct SpoolmanClient {
    enum Failure: LocalizedError {
        case badURL, http(Int, String), notJSON
        var errorDescription: String? {
            switch self {
            case .badURL: return "That doesn't look like a server address. Try http://192.168.1.20:7912"
            case .http(let code, let body): return "Spoolman answered \(code). \(body.prefix(160))"
            case .notJSON: return "Spoolman sent something unexpected."
            }
        }
    }

    let base: URL
    var session: URLSession = .shared

    init(address: String) throws {
        var a = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty { throw Failure.badURL }
        if !a.contains("://") { a = "http://" + a }
        while a.hasSuffix("/") { a.removeLast() }
        guard let u = URL(string: a), u.host != nil else { throw Failure.badURL }
        base = u
    }

    func get(_ path: String, query: [String: String] = [:]) async throws -> Any {
        try await request("GET", path, query: query, body: nil)
    }
    @discardableResult
    func send(_ method: String, _ path: String, body: [String: Any]) async throws -> [String: Any] {
        (try await request(method, path, query: [:], body: body)) as? [String: Any] ?? [:]
    }

    private func request(_ method: String, _ path: String, query: [String: String], body: [String: Any]?) async throws -> Any {
        var comps = URLComponents(url: base.appendingPathComponent("api/v1" + path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { comps?.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        guard let url = comps?.url else { throw Failure.badURL }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = method
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw Failure.http(code, String(data: data, encoding: .utf8) ?? "") }
        guard let obj = try? JSONSerialization.jsonObject(with: data) else { throw Failure.notJSON }
        return obj
    }

    /// Returns a short description of the server if it's reachable.
    func ping() async throws -> String {
        let info = try await get("/info") as? [String: Any]
        let v = info?["version"] as? String ?? "?"
        return "Spoolman \(v)"
    }
}
