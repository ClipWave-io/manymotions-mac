import AVFoundation
import Foundation
import MCP
import Testing
@testable import ManyMotions

@Suite("Audio-only export and recording onto the timeline")
@MainActor
struct AudioExportAndRecordingTests {
    private static func writeTone(seconds: Double, amplitude: Float = 0.5) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tone-\(UUID().uuidString).wav")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let frames = AVAudioFrameCount(seconds * 48_000)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        buffer.frameLength = frames
        let samples = try #require(buffer.floatChannelData?[0])
        for i in 0..<Int(frames) { samples[i] = amplitude * sin(2 * .pi * 440 * Float(i) / 48_000) }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
        return url
    }

    private static func peak(of url: URL) throws -> (peak: Float, seconds: Double) {
        let file = try AVAudioFile(forReading: url)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        var peak: Float = 0
        for channel in 0..<Int(buffer.format.channelCount) {
            let data = try #require(buffer.floatChannelData?[channel])
            for i in 0..<Int(buffer.frameLength) { peak = max(peak, abs(data[i])) }
        }
        return (peak, Double(file.length) / file.processingFormat.sampleRate)
    }

    private func export(_ timeline: Timeline, tone: URL, format: ExportFormat) async throws -> URL {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("mix-\(UUID().uuidString).\(format.fileExtension)")
        let editor = EditorViewModel()
        editor.mediaAssets = [MediaAsset(id: "tone", url: tone, type: .audio, name: "tone", duration: 2)]
        editor.mediaManifest.entries = [MediaManifestEntry(id: "tone", name: "tone", type: .audio, source: .external(absolutePath: tone.path), duration: 2)]
        let service = ExportService()
        await service.export(
            timeline: timeline, resolver: editor.mediaResolver, format: format,
            resolution: .matchTimeline, outputURL: output
        )
        #expect(service.error == nil, "\(service.error ?? "")")
        return output
    }

    private func toneTimeline(muted: Bool = false) -> Timeline {
        var track = Fixtures.audioTrack(clips: [Fixtures.clip(mediaRef: "tone", mediaType: .audio, start: 15, duration: 45)])
        track.muted = muted
        return Fixtures.timeline(tracks: [track])
    }

    @Test(arguments: [ExportFormat.wav, .aac])
    func audioExportRendersTheTimelineMix(_ format: ExportFormat) async throws {
        let tone = try Self.writeTone(seconds: 2)
        defer { try? FileManager.default.removeItem(at: tone) }
        let output = try await export(toneTimeline(), tone: tone, format: format)
        defer { try? FileManager.default.removeItem(at: output) }
        let result = try Self.peak(of: output)
        #expect(result.peak > 0.2)
        #expect(abs(result.seconds - 2) < 0.1)
        let tracks = try await AVURLAsset(url: output).loadTracks(withMediaType: .video)
        #expect(tracks.isEmpty)
    }

    @Test func mutedTracksStayOutOfTheMix() async throws {
        let tone = try Self.writeTone(seconds: 2)
        defer { try? FileManager.default.removeItem(at: tone) }
        var timeline = toneTimeline(muted: true)
        timeline.tracks.append(Fixtures.audioTrack(clips: [
            Fixtures.clip(mediaRef: "tone", mediaType: .audio, start: 0, duration: 60, volume: 0),
        ]))
        let output = try await export(timeline, tone: tone, format: .wav)
        defer { try? FileManager.default.removeItem(at: output) }
        #expect(try Self.peak(of: output).peak < 0.01)
    }

    @Test func exportToolQueuesAudioModeAndValidatesFormats() async throws {
        let harness = ToolHarness(timeline: toneTimeline())
        try await MCPTestSession.run(harness) { client in
            let properties = try await MCPTestSession.schemaProperties(client, tool: "export_project")
            let modes = try #require(properties["mode"]?.objectValue?["enum"]?.arrayValue).compactMap(\.stringValue)
            #expect(modes.contains("audio"))

            let wrong = try await client.callTool(name: "export_project", arguments: [
                "mode": .string("video"), "audioFormat": .string("wav"), "outputPath": .string("/tmp/x.mp4"),
            ])
            #expect(wrong.isError == true)
            let badFormat = try await client.callTool(name: "export_project", arguments: [
                "mode": .string("audio"), "audioFormat": .string("mp3"), "outputPath": .string("/tmp/x.mp3"),
            ])
            #expect(badFormat.isError == true)

            let path = FileManager.default.temporaryDirectory.appendingPathComponent("agent-mix-\(UUID().uuidString).wav").path
            let queued = try await client.callTool(name: "export_project", arguments: [
                "mode": .string("audio"), "audioFormat": .string("wav"), "outputPath": .string(path),
            ])
            #expect(queued.isError != true, "\(MCPTestSession.text(queued.content))")
            let payload = try MCPTestSession.payload(queued.content)
            #expect(payload["format"] as? String == "WAV")
            #expect((payload["path"] as? String)?.hasSuffix(".wav") == true)
            if let id = (payload["jobId"] as? String).flatMap(UUID.init(uuidString:)) { harness.exportQueue.cancel(id) }
        }
        let silent = ToolHarness(timeline: toneTimeline(muted: true))
        let refused = await silent.runRaw("export_project", args: ["mode": "audio", "outputPath": "/tmp/silent.m4a"])
        #expect(refused.isError)
    }

    @Test func recordedTakeLandsAtTheStartFrameAsOneUndoStep() async throws {
        let editor = EditorViewModel()
        editor.timeline = Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [Fixtures.clip(id: "v", start: 0, duration: 120)])])
        let manager = UndoManager()
        editor.undo.attach(manager)
        let take = try Self.writeTone(seconds: 2)
        let before = editor.timeline
        try await editor.placeRecordedTake(MicrophoneRecorder.Take(url: take, durationSeconds: 2), at: 30, recordedAt: Date())
        let audio = try #require(editor.timeline.tracks.first { $0.type == .audio }?.clips.first)
        #expect(audio.startFrame == 30)
        #expect(audio.durationFrames == 60)
        #expect(audio.mediaType == .audio)
        #expect(editor.selectedClipIds == [audio.id])
        let asset = try #require(editor.mediaAssets.first { $0.id == audio.mediaRef })
        defer { try? FileManager.default.removeItem(at: asset.url) }
        manager.undo()
        #expect(editor.timeline == before)
    }
}
