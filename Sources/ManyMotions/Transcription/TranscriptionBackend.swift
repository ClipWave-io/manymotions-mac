import Foundation

/// Cloud transcription jobs (contract §7).
enum TranscriptionBackend {
    static func submit(
        fileURL: String,
        durationSeconds: Double,
        language: String?,
        projectId: String?
    ) async throws -> BackendTranscriptionSubmit {
        try await ManyMotionsAPI.post(
            "transcriptions",
            body: BackendTranscriptionRequest(
                fileUrl: fileURL,
                durationSeconds: durationSeconds,
                languageMode: language == nil ? "auto" : "specific",
                language: language,
                projectId: projectId
            )
        )
    }

    static func job(id: String) async throws -> BackendTranscriptionJob {
        try await ManyMotionsAPI.get("transcriptions/\(id)")
    }

    static func waitForResult(jobId: String) async throws -> TranscriptionResult {
        let clock = ContinuousClock()
        let started = clock.now
        while true {
            try Task.checkCancellation()
            let job = try await job(id: jobId)
            switch job.status {
            case .succeeded:
                guard let resultUrl = job.resultUrl else {
                    throw TranscriptionBackendError.failed("Transcription finished without a result")
                }
                return try await result(at: resultUrl)
            case .failed:
                throw TranscriptionBackendError.failed(job.errorMessage ?? "Transcription failed")
            case .queued, .running:
                try await Task.sleep(for: clock.now - started < .seconds(120) ? .seconds(2) : .seconds(5))
            }
        }
    }

    private static func result(at resultUrl: String) async throws -> TranscriptionResult {
        guard let url = URL(string: resultUrl) else {
            throw TranscriptionBackendError.failed("Invalid transcription result URL")
        }
        let (data, urlResponse) = try await URLSession.shared.data(from: url)
        guard let http = urlResponse as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw TranscriptionBackendError.failed("Could not download transcription result")
        }
        return try JSONDecoder().decode(TranscriptionResult.self, from: data)
    }
}

enum BackendTranscriptionStatus: String, Decodable, Sendable {
    case queued, running, succeeded, failed
}

struct BackendTranscriptionSubmit: Decodable, Sendable {
    let jobId: String
}

struct BackendTranscriptionJob: Decodable, Sendable {
    let id: String
    let status: BackendTranscriptionStatus
    let errorMessage: String?
    let resultUrl: String?
}

private struct BackendTranscriptionRequest: Encodable, Sendable {
    let fileUrl: String
    let durationSeconds: Double
    let languageMode: String
    let language: String?
    let projectId: String?
}

enum TranscriptionBackendError: LocalizedError {
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .failed(let message): message
        }
    }
}
