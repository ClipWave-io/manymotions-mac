import Foundation

/// Where the motion renderer lives: Node, the Remotion bundle and `render.mjs`, plus Chrome Headless Shell.
/// An installed runtime holds `bin/node`, `render.mjs`, `bundle/`, `node_modules/` and `chrome/chrome-headless-shell`;
/// a dev checkout's `motion/` folder (scripts/render.mjs, build/bundle, system Node) works too.
struct MotionRuntime: Sendable, Equatable {
    let node: URL
    let script: URL
    let serveURL: URL
    let browser: URL?

    static let version = "1"
    static let downloadURL = URL(string: "https://github.com/ClipWave-io/manymotions-mac/releases/download/motion-runtime-\(version)/motion-runtime-darwin-arm64.tar.gz")!

    nonisolated static var installFolder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("ManyMotions/MotionRuntime-\(version)", isDirectory: true)
    }

    /// `MANYMOTIONS_MOTION_RUNTIME`, else the installed runtime. Touches the filesystem: call off the main actor.
    nonisolated static func locate() -> MotionRuntime? {
        var folders: [URL] = []
        if let override = ProcessInfo.processInfo.environment["MANYMOTIONS_MOTION_RUNTIME"], !override.isEmpty {
            folders.append(URL(fileURLWithPath: override, isDirectory: true))
        }
        folders.append(installFolder)
        return folders.lazy.compactMap(runtime(in:)).first
    }

    nonisolated static func runtime(in root: URL) -> MotionRuntime? {
        let fm = FileManager.default
        let exists = { (url: URL) in fm.fileExists(atPath: url.path) }
        guard let script = [root.appendingPathComponent("render.mjs"), root.appendingPathComponent("scripts/render.mjs")].first(where: exists),
              let bundle = [root.appendingPathComponent("bundle"), root.appendingPathComponent("build/bundle")]
                .first(where: { exists($0.appendingPathComponent("index.html")) }),
              let node = [root.appendingPathComponent("bin/node"), URL(fileURLWithPath: "/opt/homebrew/bin/node"), URL(fileURLWithPath: "/usr/local/bin/node")]
                .first(where: { fm.isExecutableFile(atPath: $0.path) })
        else { return nil }
        let browser = root.appendingPathComponent("chrome/chrome-headless-shell")
        return MotionRuntime(node: node, script: script, serveURL: bundle, browser: fm.isExecutableFile(atPath: browser.path) ? browser : nil)
    }
}

enum MotionOutputFormat: String, Sendable {
    /// ProRes 4444 with alpha, for overlays.
    case prores4444
    /// H.264, for full-frame graphics.
    case h264
}

struct MotionRenderJob: Sendable {
    let templateId: String
    let props: [String: MotionValue]
    let format: MotionOutputFormat
    let output: URL
}

struct MotionRenderError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Renders motion templates one at a time with the Node runtime, off the main actor.
actor MotionRenderer {
    static let shared = MotionRenderer()

    typealias Stub = @Sendable (MotionRenderJob) async throws -> Void
    private var stub: Stub?

    /// Tests replace the Node render with a closure that writes `job.output`.
    func setStub(_ stub: Stub?) { self.stub = stub }

    func isAvailable() -> Bool { stub != nil || MotionRuntime.locate() != nil }

    func render(_ job: MotionRenderJob, progress: (@Sendable (Double) -> Void)? = nil) async throws {
        if let stub {
            try await stub(job)
            return
        }
        guard let runtime = MotionRuntime.locate() else {
            throw MotionRenderError(message: "The motion renderer isn't installed. Install it from Templates › Motion (a one-time download, about \(MotionRuntimeInstaller.approximateSizeMB) MB), then try again.")
        }
        try await Self.run(job, runtime: runtime, progress: progress)
    }

    @concurrent
    private static func run(_ job: MotionRenderJob, runtime: MotionRuntime, progress: (@Sendable (Double) -> Void)?) async throws {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("mm-motion-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }

        var payload: [String: Any] = [
            "serveUrl": runtime.serveURL.path,
            "id": job.templateId,
            "props": job.props.mapValues(\.json),
            "out": job.output.path,
            "format": job.format.rawValue,
            "concurrency": max(1, min(4, ProcessInfo.processInfo.activeProcessorCount / 3)),
        ]
        if let browser = runtime.browser { payload["browserExecutable"] = browser.path }
        let jobFile = work.appendingPathComponent("job.json")
        try JSONSerialization.data(withJSONObject: payload).write(to: jobFile)

        let process = Process()
        process.executableURL = runtime.node
        process.arguments = [runtime.script.path, jobFile.path]
        process.currentDirectoryURL = runtime.script.deletingLastPathComponent()
        process.qualityOfService = .userInitiated
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        let collector = LineCollector(progress: progress)
        stdout.fileHandleForReading.readabilityHandler = { handle in
            collector.consume(handle.availableData)
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                process.terminationHandler = { _ in continuation.resume() }
                do { try process.run() } catch {
                    process.terminationHandler = nil
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            process.terminate()
        }
        stdout.fileHandleForReading.readabilityHandler = nil
        collector.consume(stdout.fileHandleForReading.readDataToEndOfFile())
        try Task.checkCancellation()
        if let error = collector.error {
            throw MotionRenderError(message: "Motion render failed: \(error)")
        }
        guard process.terminationStatus == 0, fm.fileExists(atPath: job.output.path) else {
            let tail = String(decoding: stderr.fileHandleForReading.readDataToEndOfFile().suffix(600), as: UTF8.self)
            throw MotionRenderError(message: "Motion render failed (exit \(process.terminationStatus)). \(tail)")
        }
    }
}

/// Parses the renderer's JSON lines; called from the pipe's reader thread only.
private final class LineCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()
    private var failure: String?
    private let progress: (@Sendable (Double) -> Void)?

    init(progress: (@Sendable (Double) -> Void)?) { self.progress = progress }

    var error: String? { lock.withLock { failure } }

    func consume(_ data: Data) {
        guard !data.isEmpty else { return }
        let lines: [Data] = lock.withLock {
            buffer.append(data)
            var out: [Data] = []
            while let newline = buffer.firstIndex(of: 0x0A) {
                out.append(buffer[buffer.startIndex..<newline])
                buffer.removeSubrange(buffer.startIndex...newline)
            }
            return out
        }
        for line in lines {
            guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
            if let value = object["progress"] as? Double { progress?(value) }
            if let message = object["error"] as? String { lock.withLock { failure = message } }
        }
    }
}

/// Downloads and unpacks the motion runtime into Application Support.
enum MotionRuntimeInstaller {
    static let approximateSizeMB = 190

    @concurrent
    static func install(progress: (@Sendable (Double) -> Void)? = nil) async throws {
        let fm = FileManager.default
        let destination = MotionRuntime.installFolder
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".motion-runtime-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        let (archive, response) = try await URLSession.shared.download(from: MotionRuntime.downloadURL)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw MotionRenderError(message: "Couldn't download the motion renderer (HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)).")
        }
        progress?(0.8)
        let tar = Process()
        tar.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        tar.arguments = ["-xzf", archive.path, "-C", staging.path]
        try tar.run()
        tar.waitUntilExit()
        try? fm.removeItem(at: archive)
        guard tar.terminationStatus == 0 else { throw MotionRenderError(message: "Couldn't unpack the motion renderer.") }
        let unpacked = staging.appendingPathComponent("motion-runtime", isDirectory: true)
        if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
        try fm.moveItem(at: unpacked, to: destination)
        progress?(1)
    }
}
