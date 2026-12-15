import Foundation

/// Voice search for text-to-speech models: the model's standard voices from the catalogue plus the
/// server's voice library (`GET /voices`, see MANYMOTIONS_API.md). When the library endpoint is missing
/// or unreachable, search falls back to the standard voices and says so.
enum VoiceLibrary {
    struct Voice: Decodable, Sendable, Hashable {
        let id: String
        let name: String
        let gender: String?
        let language: String?
        let accent: String?
        let age: String?
        let description: String?
        let category: String?
        let previewUrl: String?
    }

    struct Page: Decodable, Sendable {
        let voices: [Voice]
        let hasMore: Bool
    }

    struct Query: Sendable, Equatable {
        var model: String
        var query: String?
        var gender: String?
        var language: String?
        var page: Int = 1

        var items: [URLQueryItem] {
            var items = [URLQueryItem(name: "model", value: model), URLQueryItem(name: "page", value: String(page))]
            if let query, !query.isEmpty { items.append(URLQueryItem(name: "query", value: query)) }
            if let gender { items.append(URLQueryItem(name: "gender", value: gender)) }
            if let language { items.append(URLQueryItem(name: "language", value: language)) }
            return items
        }
    }

    enum LibraryResult: Sendable {
        case page(Page)
        case unavailable(String)
    }

    /// Fetches one page from the server's voice library.
    typealias Fetch = @Sendable (Query) async throws -> Page

    static let liveFetch: Fetch = { query in
        // Served without sign-in, like /models (contract §5a).
        try await ManyMotionsAPI.get("voices", query: query.items, authenticated: ManyMotionsAPI.currentToken != nil)
    }

    static func search(_ query: Query, fetch: Fetch = liveFetch) async -> LibraryResult {
        do {
            return .page(try await fetch(query))
        } catch let error as ManyMotionsAPIError {
            switch error {
            case .signedOut: return .unavailable("Sign in to ManyMotions to search the voice library.")
            case .api(_, .notFound, _): return .unavailable("The voice library isn't available on this server yet.")
            case .api(_, .invalidRequest, let message): return .unavailable(message)
            default: return .unavailable(error.localizedDescription)
            }
        } catch {
            return .unavailable(error.localizedDescription)
        }
    }

    /// Standard voices of a model matching the query words (they carry no gender or language tags).
    static func standardVoices(_ voices: [String], query: String?) -> [String] {
        let words = (query ?? "").lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return voices }
        return voices.filter { voice in words.allSatisfy { voice.lowercased().contains($0) } }
    }
}
