import Foundation
import Security

final class KeychainSessionStore: SessionStore {
    private let service = "com.tripwallet.session"
    private let account = "supabase"

    func loadSession() throws -> UserSession? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        if status == errSecItemNotFound {
            return nil
        }

        guard status == errSecSuccess, let data = item as? Data else {
            throw BackendError.invalidResponse
        }

        do {
            return try JSONDecoder.supabase.decode(UserSession.self, from: data)
        } catch {
            try clearSession()
            return nil
        }
    }

    func saveSession(_ session: UserSession) throws {
        let data = try JSONEncoder.supabase.encode(session)
        try clearSession()

        var query = baseQuery()
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw BackendError.invalidResponse
        }
    }

    func clearSession() throws {
        let status = SecItemDelete(baseQuery() as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw BackendError.invalidResponse
        }
    }

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}
