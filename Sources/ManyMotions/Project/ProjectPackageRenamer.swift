import AppKit

/// Renames a project package in place; the registry follows the move so the project keeps its id.
@MainActor
enum ProjectPackageRenamer {
    static func rename(projectAt url: URL, to name: String, openDocument: VideoProject?) async throws -> URL {
        guard !name.isEmpty, name.count <= 200, !name.contains("/"), !name.contains(":"),
              name != ".", name != "..", !name.hasPrefix("."),
              name.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw ProjectError.invalidName(name)
        }
        let destination = url.deletingLastPathComponent()
            .appendingPathComponent(name)
            .appendingPathExtension(Project.fileExtension)
        let caseOnlyChange = destination.path.lowercased() == url.path.lowercased()
        let taken = try await Task.detached(priority: .userInitiated) {
            FileManager.default.fileExists(atPath: destination.path)
        }.value
        guard caseOnlyChange || !taken else { throw ProjectError.nameTaken(destination) }

        if let openDocument {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                openDocument.move(to: destination) { error in
                    if let error { continuation.resume(throwing: error) } else { continuation.resume() }
                }
            }
            return destination
        }
        try await Task.detached(priority: .userInitiated) {
            var coordinationError: NSError?
            var moveError: Error?
            NSFileCoordinator().coordinate(
                writingItemAt: url, options: .forMoving,
                writingItemAt: destination, options: .forReplacing,
                error: &coordinationError
            ) { source, target in
                do { try FileManager.default.moveItem(at: source, to: target) } catch { moveError = error }
            }
            if let error = coordinationError ?? moveError { throw error }
        }.value
        ProjectRegistry.shared.updateURL(from: url, to: destination)
        return destination
    }
}
