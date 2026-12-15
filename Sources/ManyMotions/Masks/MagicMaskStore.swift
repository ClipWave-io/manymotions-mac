import Foundation

/// Background mask jobs and which mask versions exist in the project package. Narrow observation scope
/// so progress ticks only redraw mask rows.
@MainActor
@Observable
final class MagicMaskStore {
    enum Status: Equatable {
        case ready
        case tracking(progress: Double)
        case failed(String)
        /// Not rendered and not running (e.g. reopened before it finished).
        case pending

        var agentValue: String {
            switch self {
            case .ready: "ready"
            case .tracking: "tracking"
            case .failed: "failed"
            case .pending: "pending"
            }
        }
    }

    private(set) var progress: [String: Double] = [:]
    private(set) var failures: [String: String] = [:]
    private(set) var ready: Set<String> = []
    private(set) var hasScannedPackage = false
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var scanTask: Task<Void, Never>?

    func status(version: String) -> Status {
        if ready.contains(version) { return .ready }
        if let progress = progress[version] { return .tracking(progress: progress) }
        if let failure = failures[version] { return .failed(failure) }
        return .pending
    }

    func isRunning(_ version: String) -> Bool { tasks[version] != nil }

    /// Progress of every running job, for the toolbar indicator.
    var runningProgress: [Double] { Array(progress.values) }

    func begin(_ version: String, task: Task<Void, Never>) {
        failures[version] = nil
        progress[version] = 0
        tasks[version] = task
    }

    func report(_ version: String, progress value: Double) {
        guard tasks[version] != nil else { return }
        progress[version] = value
    }

    func finish(_ version: String, failure: String?) {
        tasks[version] = nil
        progress[version] = nil
        if let failure { failures[version] = failure } else { ready.insert(version) }
    }

    func cancel(_ version: String) {
        tasks.removeValue(forKey: version)?.cancel()
        progress[version] = nil
    }

    func cancelAll() {
        for task in tasks.values { task.cancel() }
        tasks.removeAll()
        progress.removeAll()
        scanTask?.cancel()
        scanTask = nil
    }

    func clearFailure(_ version: String) { failures[version] = nil }

    /// Reads the package's rendered mask versions once per project, off the main actor.
    func scanPackage(mediaDirectory: URL?, then completion: @escaping @MainActor (_ foundAny: Bool) -> Void) {
        guard scanTask == nil, !hasScannedPackage else { return }
        scanTask = Task { [weak self] in
            let found = await Self.renderedVersions(in: mediaDirectory)
            guard let self, !Task.isCancelled else { return }
            self.ready.formUnion(found)
            self.hasScannedPackage = true
            self.scanTask = nil
            completion(!found.isEmpty)
        }
    }

    /// The package moved or changed: rescan before trusting `ready`. Running jobs commit to the new package.
    func invalidatePackageScan() {
        scanTask?.cancel()
        scanTask = nil
        ready.removeAll()
        hasScannedPackage = false
    }

    @concurrent
    private static func renderedVersions(in directory: URL?) async -> Set<String> {
        guard let directory,
              let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return [] }
        var versions = Set<String>()
        for name in names where name.hasPrefix("mask-") && name.hasSuffix(".mov") {
            let version = String(name.dropFirst(5).dropLast(4))
            if names.contains(SubjectMask.framesFileName(version: version)) { versions.insert(version) }
        }
        return versions
    }
}

/// Staging and loading of mask files; everything here runs off the main actor.
enum MagicMaskFiles {
    @concurrent
    static func stage(_ frames: MagicMaskFrames) async throws -> (video: URL, frames: URL) {
        let video = FileIO.temporaryFileURL(pathExtension: "mov")
        do {
            try await frames.writeVideo(to: video)
            let sidecar = try FileIO.stageData(try frames.encoded(), pathExtension: "mmask")
            return (video, sidecar)
        } catch {
            try? FileManager.default.removeItem(at: video)
            throw error
        }
    }

    @concurrent
    static func loadFrames(at url: URL) async throws -> MagicMaskFrames {
        try MagicMaskFrames.decode(try Data(contentsOf: url, options: .mappedIfSafe))
    }
}
