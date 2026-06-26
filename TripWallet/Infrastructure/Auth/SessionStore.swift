import Foundation

protocol SessionStore {
    func loadSession() throws -> UserSession?
    func saveSession(_ session: UserSession) throws
    func clearSession() throws
}
