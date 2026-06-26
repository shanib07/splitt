import Foundation

final class SupabaseReceiptImageStorageService: ReceiptImageStorageService {
    private let configuration: SupabaseConfiguration
    private let sessionStore: SessionStore
    private let urlSession: URLSession
    private let bucketName = "receipt-images"

    init(configuration: SupabaseConfiguration, sessionStore: SessionStore = KeychainSessionStore(), urlSession: URLSession = .shared) {
        self.configuration = configuration
        self.sessionStore = sessionStore
        self.urlSession = urlSession
    }

    func uploadReceiptImage(_ request: ReceiptImageUploadRequest) async throws -> StoredReceiptImage {
        guard let session = try sessionStore.loadSession() else {
            throw BackendError.unauthorized
        }

        let path = "\(request.tripID.uuidString.lowercased())/\(request.expenseID.uuidString.lowercased()).jpg"
        var urlRequest = URLRequest(url: configuration.projectURL.appendingPathComponent("storage/v1/object/\(bucketName)/\(path)"))
        urlRequest.httpMethod = "POST"
        urlRequest.setValue(configuration.anonKey, forHTTPHeaderField: "apikey")
        urlRequest.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue(request.contentType, forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = request.imageData

        let (_, response) = try await urlSession.data(for: urlRequest)
        guard let httpResponse = response as? HTTPURLResponse, 200..<300 ~= httpResponse.statusCode else {
            throw BackendError.invalidResponse
        }

        return StoredReceiptImage(storagePath: path, publicURL: nil)
    }

    func deleteReceiptImage(at storagePath: String) async throws {
        guard let session = try sessionStore.loadSession() else {
            throw BackendError.unauthorized
        }

        var urlRequest = URLRequest(url: configuration.projectURL.appendingPathComponent("storage/v1/object/\(bucketName)/\(storagePath)"))
        urlRequest.httpMethod = "DELETE"
        urlRequest.setValue(configuration.anonKey, forHTTPHeaderField: "apikey")
        urlRequest.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")

        let (_, response) = try await urlSession.data(for: urlRequest)
        guard let httpResponse = response as? HTTPURLResponse, 200..<300 ~= httpResponse.statusCode else {
            throw BackendError.invalidResponse
        }
    }
}
