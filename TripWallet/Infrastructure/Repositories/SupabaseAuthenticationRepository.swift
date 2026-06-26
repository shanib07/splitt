import Foundation

final class SupabaseAuthenticationRepository: AuthenticationRepository {
    private let httpClient: SupabaseHTTPClient
    private let sessionStore: SessionStore

    init(httpClient: SupabaseHTTPClient, sessionStore: SessionStore = KeychainSessionStore()) {
        self.httpClient = httpClient
        self.sessionStore = sessionStore
    }

    func restoreSession() async throws -> UserSession? {
        guard let session = try sessionStore.loadSession() else {
            return nil
        }

        if session.isExpired {
            return try await refreshSession()
        }

        return session
    }

    func signUp(email: String, password: String) async throws -> AuthenticationResult {
        let response: AuthResponse = try await httpClient.send(
            path: "auth/v1/signup",
            method: "POST",
            body: EmailPasswordRequest(email: email, password: password)
        )

        switch try response.toAuthenticationResult(fallbackEmail: email) {
        case .signedIn(let session):
            try sessionStore.saveSession(session)
            return .signedIn(session)
        case .confirmationRequired(let email):
            return .confirmationRequired(email: email)
        }
    }

    func signIn(email: String, password: String) async throws -> UserSession {
        let response: AuthResponse = try await httpClient.send(
            path: "auth/v1/token?grant_type=password",
            method: "POST",
            body: EmailPasswordRequest(email: email, password: password)
        )
        let session = try response.toUserSession()
        try sessionStore.saveSession(session)
        return session
    }

    func signInWithApple(identityToken: String, nonce: String?) async throws -> UserSession {
        let response: AuthResponse = try await httpClient.send(
            path: "auth/v1/token?grant_type=id_token",
            method: "POST",
            body: AppleIDTokenRequest(provider: "apple", idToken: identityToken, nonce: nonce)
        )
        let session = try response.toUserSession()
        try sessionStore.saveSession(session)
        return session
    }

    func refreshSession() async throws -> UserSession {
        guard let existingSession = try sessionStore.loadSession() else {
            throw BackendError.unauthorized
        }

        let response: AuthResponse = try await httpClient.send(
            path: "auth/v1/token?grant_type=refresh_token",
            method: "POST",
            body: RefreshTokenRequest(refreshToken: existingSession.refreshToken)
        )
        let session = try response.toUserSession()
        try sessionStore.saveSession(session)
        return session
    }

    func signOut() async throws {
        if let session = try sessionStore.loadSession() {
            let _: EmptySupabaseResponse = try await httpClient.send(
                path: "auth/v1/logout",
                method: "POST",
                accessToken: session.accessToken
            )
        }

        try sessionStore.clearSession()
    }
}

private struct EmailPasswordRequest: Encodable {
    let email: String
    let password: String
}

private struct AppleIDTokenRequest: Encodable {
    let provider: String
    let idToken: String
    let nonce: String?
}

private struct RefreshTokenRequest: Encodable {
    let refreshToken: String
}

private struct AuthResponse: Decodable {
    let accessToken: String?
    let refreshToken: String?
    let expiresIn: TimeInterval?
    let user: SupabaseAuthUser?
    let session: SupabaseAuthSession?
    let id: String?
    let email: String?

    func toAuthenticationResult(fallbackEmail: String?) throws -> AuthenticationResult {
        if let session = try makeUserSession() {
            return .signedIn(session)
        }

        if let responseUser {
            return .confirmationRequired(email: responseUser.email ?? fallbackEmail)
        }

        throw BackendError.invalidResponse
    }

    func toUserSession() throws -> UserSession {
        guard let session = try makeUserSession() else {
            throw BackendError.invalidResponse
        }

        return session
    }

    private func makeUserSession() throws -> UserSession? {
        let accessToken = accessToken ?? session?.accessToken
        let refreshToken = refreshToken ?? session?.refreshToken
        let expiresIn = expiresIn ?? session?.expiresIn
        let user = responseUser

        guard accessToken != nil || refreshToken != nil || expiresIn != nil else {
            return nil
        }

        guard
            let accessToken,
            let refreshToken,
            let expiresIn,
            let user,
            let userID = UUID(uuidString: user.id)
        else {
            throw BackendError.invalidResponse
        }

        return UserSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: Date().addingTimeInterval(expiresIn),
            userID: userID,
            email: user.email
        )
    }

    private var responseUser: SupabaseAuthUser? {
        if let user = user ?? session?.user {
            return user
        }

        guard let id else {
            return nil
        }

        return SupabaseAuthUser(id: id, email: email)
    }
}

private struct SupabaseAuthSession: Decodable {
    let accessToken: String?
    let refreshToken: String?
    let expiresIn: TimeInterval?
    let user: SupabaseAuthUser?
}

private struct SupabaseAuthUser: Decodable {
    let id: String
    let email: String?
}
