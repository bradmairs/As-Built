import Foundation
import Observation

/// App-wide state: which server, who is signed in.
@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable { case starting, signedOut, signedIn(AuthUser) }

    private(set) var phase: Phase = .starting
    private(set) var client: APIClient?
    /// Bumped after an upload or edit so lists elsewhere can reload.
    var revision = 0

    private static let serverKey = "serverURL"
    var serverAddress: String { UserDefaults.standard.string(forKey: Self.serverKey) ?? "" }

    var user: AuthUser? { if case .signedIn(let u) = phase { u } else { nil } }
    var isAdmin: Bool { user?.isAdmin ?? false }

    init() {
        if let url = APIClient.normalise(serverAddress) { client = makeClient(url) }
    }

    private func makeClient(_ url: URL) -> APIClient {
        let c = APIClient(baseURL: url)
        c.onUnauthorized = { [weak self] in Task { @MainActor in self?.phase = .signedOut } }
        return c
    }

    /// On launch: still signed in from last time (the session cookie persists)?
    func restore() async {
        guard let client else { phase = .signedOut; return }
        do { phase = .signedIn(try await client.me()) } catch { phase = .signedOut }
    }

    enum LoginStep { case done, needsCode(challengeToken: String) }

    func signIn(server: String, username: String, password: String) async throws -> LoginStep {
        guard let url = APIClient.normalise(server) else {
            throw APIError(status: 0, message: "Enter your Engineering Archive's address, like nas.local:8080")
        }
        UserDefaults.standard.set(url.absoluteString, forKey: Self.serverKey)
        let c = makeClient(url)
        client = c
        let result = try await c.login(username: username, password: password)
        if result.requiresTotp == true, let token = result.challengeToken { return .needsCode(challengeToken: token) }
        if let name = result.username, let role = result.role {
            phase = .signedIn(AuthUser(username: name, role: role))
        } else {
            phase = .signedIn(try await c.me())
        }
        return .done
    }

    func verify(challengeToken: String, code: String) async throws {
        guard let client else { return }
        phase = .signedIn(try await client.verifyTotp(challengeToken: challengeToken, code: code))
    }

    func signOut() async {
        try? await client?.logout()
        if let url = client?.baseURL {
            for cookie in HTTPCookieStorage.shared.cookies(for: url) ?? [] { HTTPCookieStorage.shared.deleteCookie(cookie) }
        }
        ImageCache.shared.removeAll()
        phase = .signedOut
    }

    func changed() { revision += 1 }
}
