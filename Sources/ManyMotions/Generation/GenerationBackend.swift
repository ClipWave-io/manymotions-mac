import Foundation

/// The RPC layer for the backend (contract §3, §5).
enum GenerationBackend {
    static func job(id: String) async throws -> BackendGenerationJob {
        try await ManyMotionsAPI.get("generations/\(id)")
    }

    static func projectActivity(projectId: String) async throws -> [BackendProjectActivityEntry] {
        try await ManyMotionsAPI.get(
            "generations/activity",
            query: [URLQueryItem(name: "projectId", value: projectId)]
        )
    }

    static func uploadReference(fileURL: URL, contentType: String) async throws -> UploadedFile {
        try await BackendStorage.upload(fileURL: fileURL, contentType: contentType)
    }

    static func submit(
        model: String,
        params: BackendGenerationParams,
        projectId: String? = nil
    ) async throws -> String {
        let result: SubmitGenerationResult = try await ManyMotionsAPI.post(
            "generations",
            body: SubmitGenerationRequest(model: model, params: params, projectId: projectId)
        )
        return result.jobId
    }

    static func enhanceDraft(sourceJobId: String) async throws -> String {
        let result: SubmitGenerationResult = try await ManyMotionsAPI.post(
            "generations/enhance",
            body: ["sourceJobId": sourceJobId]
        )
        return result.jobId
    }
}

// MARK: - Backend generation types

enum BackendGenerationParams: Encodable, Sendable {
    case video(VideoGenerationParams)
    case image(ImageGenerationParams)
    case audio(AudioGenerationParams)
    case upscale(UpscaleGenerationParams)

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .video(let p): try c.encode(p)
        case .image(let p): try c.encode(p)
        case .audio(let p): try c.encode(p)
        case .upscale(let p): try c.encode(p)
        }
    }
}

enum BackendGenerationStatus: String, Decodable, Sendable {
    case queued, running, succeeded, failed
}

struct BackendGenerationJob: Decodable, Sendable {
    /// One separated stem of a stem-separation job (contract §5).
    struct Stem: Decodable, Sendable, Equatable {
        let role: String
        let url: String
    }

    let _id: String
    let status: BackendGenerationStatus
    let resultUrls: [String]?
    var resultStems: [Stem]? = nil
    let errorMessage: String?
    let costCredits: Int?
    let refundedCredits: Int?
    let completedAt: Double?
}

struct BackendProjectActivityEntry: Decodable, Sendable, Identifiable {
    enum Kind: String, Decodable, Sendable {
        case generation
        case failed
        case refund
    }

    let id: String
    let kind: Kind
    let model: String
    let credits: Int
    let createdAt: Double

    var creditImpact: Int {
        kind == .refund ? -credits : credits
    }

    var createdDate: Date {
        Date(timeIntervalSince1970: createdAt / 1_000)
    }
}

private struct SubmitGenerationRequest: Encodable, Sendable {
    let model: String
    let params: BackendGenerationParams
    let projectId: String?
}

private struct SubmitGenerationResult: Decodable, Sendable {
    let jobId: String
}
