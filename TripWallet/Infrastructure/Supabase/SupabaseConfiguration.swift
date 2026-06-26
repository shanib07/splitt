import Foundation

struct SupabaseConfiguration: Equatable, Sendable {
    let projectURL: URL
    let anonKey: String

    static func load(bundle: Bundle = .main, environment: [String: String] = ProcessInfo.processInfo.environment) throws -> SupabaseConfiguration {
        let urlString = environment["TRIP_WALLET_SUPABASE_URL"]
            ?? bundle.object(forInfoDictionaryKey: "SUPABASE_URL") as? String
        let anonKey = environment["TRIP_WALLET_SUPABASE_ANON_KEY"]
            ?? bundle.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String

        guard let urlString, !urlString.isEmpty, let url = URL(string: urlString) else {
            throw BackendError.missingConfiguration("SUPABASE_URL")
        }

        guard let anonKey, !anonKey.isEmpty else {
            throw BackendError.missingConfiguration("SUPABASE_ANON_KEY")
        }

        return SupabaseConfiguration(projectURL: url, anonKey: anonKey)
    }
}
