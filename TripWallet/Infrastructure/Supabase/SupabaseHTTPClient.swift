import Foundation

struct SupabaseHTTPClient {
    private let configuration: SupabaseConfiguration
    private let urlSession: URLSession

    init(configuration: SupabaseConfiguration, urlSession: URLSession = .shared) {
        self.configuration = configuration
        self.urlSession = urlSession
    }

    func send<Response: Decodable>(
        path: String,
        method: String,
        accessToken: String? = nil,
        headers: [String: String] = [:]
    ) async throws -> Response {
        try await send(
            path: path,
            method: method,
            body: Optional<EmptyRequest>.none,
            accessToken: accessToken,
            headers: headers
        )
    }

    func send<Response: Decodable, Body: Encodable>(
        path: String,
        method: String,
        body: Body?,
        accessToken: String? = nil,
        headers: [String: String] = [:]
    ) async throws -> Response {
        guard let url = URL(string: path, relativeTo: configuration.projectURL) else {
            throw BackendError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(configuration.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        } else {
            request.setValue("Bearer \(configuration.anonKey)", forHTTPHeaderField: "Authorization")
        }

        for (field, value) in headers {
            request.setValue(value, forHTTPHeaderField: field)
        }

        if let body {
            request.httpBody = try JSONEncoder.supabase.encode(AnyEncodable(body))
        }

        let (data, response) = try await urlSession.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw BackendError.invalidResponse
        }

        switch httpResponse.statusCode {
        case 200..<300:
            if data.isEmpty, Response.self == EmptySupabaseResponse.self {
                return EmptySupabaseResponse() as! Response
            }

            return try JSONDecoder.supabase.decode(Response.self, from: data)
        default:
            if let errorMessage = SupabaseErrorResponse.message(from: data) {
                throw BackendError.validation(errorMessage)
            }

            if httpResponse.statusCode == 401 || httpResponse.statusCode == 403 {
                throw BackendError.unauthorized
            }

            throw BackendError.invalidResponse
        }
    }
}

struct EmptySupabaseResponse: Decodable {}

private struct SupabaseErrorResponse: Decodable {
    let msg: String?
    let message: String?
    let error: String?
    let errorDescription: String?

    static func message(from data: Data) -> String? {
        guard
            !data.isEmpty,
            let response = try? JSONDecoder.supabase.decode(SupabaseErrorResponse.self, from: data)
        else {
            return nil
        }

        return response.message?.nilIfBlank
            ?? response.msg?.nilIfBlank
            ?? response.errorDescription?.nilIfBlank
            ?? response.error?.nilIfBlank
    }
}

private struct EmptyRequest: Encodable {}

private struct AnyEncodable: Encodable {
    private let encodeClosure: (Encoder) throws -> Void

    init(_ value: some Encodable) {
        self.encodeClosure = value.encode
    }

    func encode(to encoder: Encoder) throws {
        try encodeClosure(encoder)
    }
}

extension JSONEncoder {
    static var supabase: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension JSONDecoder {
    static var supabase: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)

            if let date = ISO8601DateFormatter.supabaseFractional.date(from: value)
                ?? ISO8601DateFormatter.supabase.date(from: value)
                ?? DateFormatter.supabaseDateOnly.date(from: value) {
                return date
            }

            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid Supabase date: \(value)"
            )
        }
        return decoder
    }
}

private extension ISO8601DateFormatter {
    static let supabaseFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static let supabase: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
}

private extension DateFormatter {
    static let supabaseDateOnly: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

private extension String {
    var nilIfBlank: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
