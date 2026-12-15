import Foundation

struct APIError: LocalizedError {
    let status: Int
    let message: String
    var errorDescription: String? { message }
    var isUnauthorized: Bool { status == 401 }
}

/// Talks to an Engineering Archive server's REST API (backend/src/routes in that repo) the same way the web app does:
/// a session cookie from POST /api/auth/login, kept in HTTPCookieStorage.shared, so images, videos and downloads
/// loaded through URLSession.shared are signed in too.
final class APIClient: @unchecked Sendable {
    let baseURL: URL
    let session: URLSession
    /// Called when the server says the session has gone (expired, revoked, or signed out elsewhere).
    var onUnauthorized: (@Sendable () -> Void)?

    init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    /// Accepts "nas.local:8080", "http://10.0.0.5:8080/" or "https://archive.example.com"; https when no scheme is given
    /// unless the host looks local.
    static func normalise(_ raw: String) -> URL? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        guard !s.isEmpty else { return nil }
        if !s.contains("://") {
            let host = s.split(separator: ":").first.map(String.init) ?? s
            let local = host.hasSuffix(".local") || host.hasSuffix(".lan") || !host.contains(".")
                || host.split(separator: ".").allSatisfy { Int($0) != nil }
            s = (local ? "http://" : "https://") + s
        }
        guard let url = URL(string: s), url.host != nil else { return nil }
        return url
    }

    func url(_ path: String, query: [String: String?] = [:]) -> URL {
        var c = URLComponents(url: baseURL.appendingPathComponent("api" + path), resolvingAgainstBaseURL: false)!
        let items = query.compactMap { k, v in v.flatMap { $0.isEmpty ? nil : URLQueryItem(name: k, value: $0) } }
        if !items.isEmpty { c.queryItems = items.sorted { $0.name < $1.name } }
        return c.url!
    }

    // MARK: JSON

    func get<T: Decodable>(_ path: String, query: [String: String?] = [:]) async throws -> T {
        try await send(URLRequest(url: url(path, query: query)))
    }

    func post<T: Decodable>(_ path: String, body: [String: Any]? = nil) async throws -> T {
        try await send(jsonRequest("POST", path, body))
    }

    func patch<T: Decodable>(_ path: String, body: [String: Any]) async throws -> T {
        try await send(jsonRequest("PATCH", path, body))
    }

    func postVoid(_ path: String, body: [String: Any]? = nil) async throws {
        _ = try await data(jsonRequest("POST", path, body))
    }

    func delete(_ path: String) async throws {
        _ = try await data(jsonRequest("DELETE", path, nil))
    }

    private func jsonRequest(_ method: String, _ path: String, _ body: [String: Any]?) throws -> URLRequest {
        var req = URLRequest(url: url(path))
        req.httpMethod = method
        // Fastify rejects Content-Type: application/json with an empty body, so only set it with one.
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return req
    }

    private func send<T: Decodable>(_ req: URLRequest) async throws -> T {
        let body = try await data(req)
        do {
            return try JSONDecoder().decode(T.self, from: body)
        } catch {
            throw APIError(status: 0, message: "The server's answer wasn't understood (\(error.localizedDescription)). Is the app up to date with the server?")
        }
    }

    @discardableResult
    func data(_ req: URLRequest) async throws -> Data {
        var req = req
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw APIError(status: 0, message: "No answer from the server") }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode(ServerError.self, from: body))?.error
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode).capitalized
            if http.statusCode == 401, !req.url!.path.hasPrefix("/api/auth/login") { onUnauthorized?() }
            throw APIError(status: http.statusCode, message: message)
        }
        return body
    }

    // MARK: Uploads (multipart/form-data; text fields before the file, which the server reads first)

    func upload<T: Decodable>(_ path: String, fields: [String: String], fileName: String, mimeType: String, file: Data) async throws -> T {
        let boundary = "AsBuilt-\(UUID().uuidString)"
        var body = Data()
        func line(_ s: String) { body.append(Data((s + "\r\n").utf8)) }
        for (k, v) in fields.sorted(by: { $0.key < $1.key }) {
            line("--\(boundary)")
            line("Content-Disposition: form-data; name=\"\(k)\"")
            line("")
            line(v)
        }
        let safeName = fileName.replacingOccurrences(of: "\"", with: "_")
        line("--\(boundary)")
        line("Content-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"")
        line("Content-Type: \(mimeType)")
        line("")
        body.append(file)
        line("")
        line("--\(boundary)--")

        var req = URLRequest(url: url(path))
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        req.timeoutInterval = 600
        return try await send(req)
    }

    // MARK: Files

    /// Downloads to a temporary file with the original name, for Quick Look, sharing or saving.
    func download(_ path: String, fileName: String) async throws -> URL {
        var req = URLRequest(url: url(path))
        req.timeoutInterval = 600
        let (tmp, response) = try await session.download(for: req)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            if http.statusCode == 401 { onUnauthorized?() }
            throw APIError(status: http.statusCode, message: "Download failed (\(http.statusCode))")
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(fileName.isEmpty ? "download" : fileName)
        try FileManager.default.moveItem(at: tmp, to: dest)
        return dest
    }

    func mediaThumbnailURL(_ id: String) -> URL { url("/media/\(id)/thumbnail") }
    func mediaOriginalURL(_ id: String) -> URL { url("/media/\(id)/original") }

    /// The session cookies for this server, for AVPlayer (which doesn't read HTTPCookieStorage by itself).
    var cookies: [HTTPCookie] { HTTPCookieStorage.shared.cookies(for: baseURL) ?? [] }
}
