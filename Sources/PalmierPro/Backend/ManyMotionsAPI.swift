import Foundation
import Synchronization

/// HTTP client for the ManyMotions Mac API (see MANYMOTIONS_API.md).
enum ManyMotionsAPI {
    static let defaultBaseURL = URL(string: "https://manymotions.com/api/mac/v1")!

    /// nil only when Info.plist carries an unparseable override.
    static let baseURL: URL? = {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "ManyMotionsAPIBaseURL") as? String,
              !raw.isEmpty
        else { return defaultBaseURL }
        guard let url = URL(string: raw), url.scheme == "https" || url.scheme == "http" else { return nil }
        return url
    }()

    /// Website origin that serves the browser pages (connect, checkout).
    static var webOrigin: URL? {
        guard let baseURL, var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.path = ""
        components.query = nil
        return components.url
    }

    private static let token = Mutex<String?>(nil)

    static var currentToken: String? { token.withLock { $0 } }

    static func setToken(_ value: String?) {
        token.withLock { $0 = value }
    }

    // MARK: - Requests

    static func get<Response: Decodable>(
        _ path: String,
        query: [URLQueryItem] = [],
        authenticated: Bool = true
    ) async throws -> Response {
        let request = try makeRequest(path, method: "GET", query: query, authenticated: authenticated)
        return try await send(request)
    }

    static func post<Response: Decodable>(
        _ path: String,
        body: some Encodable = EmptyBody()
    ) async throws -> Response {
        var request = try makeRequest(path, method: "POST")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try await send(request)
    }

    static func makeRequest(
        _ path: String,
        method: String,
        query: [URLQueryItem] = [],
        authenticated: Bool = true
    ) throws -> URLRequest {
        guard let baseURL else { throw ManyMotionsAPIError.notConfigured }
        var url = baseURL.appendingPathComponent(path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if authenticated {
            guard let token = currentToken else { throw ManyMotionsAPIError.signedOut }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private static func send<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw ManyMotionsAPIError.transport(error.localizedDescription)
        }
        try validate(data: data, response: response)
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw ManyMotionsAPIError.transport("Malformed response: \(error.localizedDescription)")
        }
    }

    static func validate(data: Data, response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw ManyMotionsAPIError.transport("Non-HTTP response")
        }
        guard !(200..<300).contains(http.statusCode) else { return }
        let error = ManyMotionsAPIError.from(status: http.statusCode, body: data)
        if case .api(_, .unauthenticated, _) = error {
            Task { @MainActor in AccountService.shared.handleRejectedToken() }
        }
        throw error
    }
}

struct EmptyBody: Encodable, Sendable {}

enum ManyMotionsAPIError: LocalizedError, Sendable {
    enum Code: String, Sendable {
        case unauthenticated
        case insufficientCredits = "insufficient_credits"
        case paidPlanRequired = "paid_plan_required"
        case notFound = "not_found"
        case invalidRequest = "invalid_request"
        case rateLimited = "rate_limited"
        case `internal`
    }

    case notConfigured
    case signedOut
    case transport(String)
    case api(status: Int, code: Code, message: String)

    var code: Code? {
        switch self {
        case .signedOut: .unauthenticated
        case .api(_, let code, _): code
        case .notConfigured, .transport: nil
        }
    }

    var errorDescription: String? {
        switch self {
        case .notConfigured: "ManyMotions backend not configured."
        case .signedOut: "Sign in to ManyMotions to continue."
        case .transport(let message): message
        case .api(_, _, let message): message
        }
    }

    static func from(status: Int, body: Data) -> ManyMotionsAPIError {
        struct Envelope: Decodable {
            struct Inner: Decodable { let code: String; let message: String }
            let error: Inner
        }
        let envelope = try? JSONDecoder().decode(Envelope.self, from: body)
        let code = envelope.flatMap { Code(rawValue: $0.error.code) } ?? fallbackCode(status: status)
        let message = envelope?.error.message
            ?? String(data: body.prefix(500), encoding: .utf8).flatMap { $0.isEmpty ? nil : $0 }
            ?? "HTTP \(status)"
        return .api(status: status, code: code, message: message)
    }

    private static func fallbackCode(status: Int) -> Code {
        switch status {
        case 401: .unauthenticated
        case 402: .insufficientCredits
        case 403: .paidPlanRequired
        case 404: .notFound
        case 429: .rateLimited
        case 400..<500: .invalidRequest
        default: .internal
        }
    }
}
