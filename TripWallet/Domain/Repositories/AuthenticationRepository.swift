import Foundation

protocol AuthenticationRepository {
    func restoreSession() async throws -> UserSession?
    func signUp(email: String, password: String) async throws -> AuthenticationResult
    func signIn(email: String, password: String) async throws -> UserSession
    func signInWithApple(identityToken: String, nonce: String?) async throws -> UserSession
    func refreshSession() async throws -> UserSession
    func signOut() async throws
}
