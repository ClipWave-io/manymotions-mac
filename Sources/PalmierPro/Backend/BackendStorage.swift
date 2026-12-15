import Foundation

struct UploadedFile: Sendable {
    let url: String
    let expiresAt: Date
}

/// Presigned uploads (contract §3).
enum BackendStorage {
    static let maxUploadBytes: Int64 = 500 * 1024 * 1024

    @concurrent
    static func upload(fileURL: URL, contentType: String) async throws -> UploadedFile {
        let size = try fileSize(fileURL)
        guard size > 0 else { throw ManyMotionsAPIError.transport("Upload file is empty") }
        guard size <= maxUploadBytes else { throw ManyMotionsAPIError.transport("Upload exceeds 500 MB") }

        let ticket: UploadTicket = try await ManyMotionsAPI.post(
            "uploads",
            body: UploadRequest(contentType: contentType, filename: fileURL.lastPathComponent, size: size)
        )
        guard let uploadURL = URL(string: ticket.uploadUrl) else {
            throw ManyMotionsAPIError.transport("Invalid upload URL")
        }
        var request = URLRequest(url: uploadURL)
        request.httpMethod = ticket.method ?? "PUT"
        for (field, value) in ticket.headers ?? [:] {
            request.setValue(value, forHTTPHeaderField: field)
        }
        let (data, response) = try await URLSession.shared.upload(for: request, fromFile: fileURL)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let detail = String(data: data.prefix(300), encoding: .utf8) ?? ""
            throw ManyMotionsAPIError.transport("Upload failed (HTTP \(status)) \(detail)")
        }
        return UploadedFile(url: ticket.fileUrl, expiresAt: Date(timeIntervalSince1970: ticket.expiresAt / 1_000))
    }

    private static func fileSize(_ url: URL) throws -> Int64 {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values.fileSize ?? 0)
    }
}

private struct UploadRequest: Encodable, Sendable {
    let contentType: String
    let filename: String
    let size: Int64
}

private struct UploadTicket: Decodable, Sendable {
    let uploadUrl: String
    let method: String?
    let headers: [String: String]?
    let fileUrl: String
    let expiresAt: Double
}
