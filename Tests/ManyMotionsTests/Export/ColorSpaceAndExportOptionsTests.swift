import AVFoundation
import Foundation
import Testing
@testable import ManyMotions

@Suite("Output color space and export options")
@MainActor
struct ColorSpaceAndExportOptionsTests {
    private func harness() -> ToolHarness {
        let h = ToolHarness(timeline: Fixtures.timeline(tracks: [
            Fixtures.videoTrack(clips: [Fixtures.clip(id: "v", start: 0, duration: 30)]),
            Fixtures.audioTrack(clips: [Fixtures.clip(id: "a", mediaType: .audio, start: 0, duration: 30)]),
        ]))
        h.editor.undo.attach(UndoManager())
        return h
    }

    @Test func outputColorSpaceIsAnUndoableTimelineSetting() async throws {
        let h = harness()
        let result = try await h.runOK("set_project_settings", args: ["outputColorSpace": "rec2100_pq"]) as? [String: Any]
        #expect(result?["outputColorSpace"] as? String == "rec2100_pq")
        #expect(h.editor.timeline.outputColorSpace == .rec2100PQ)
        _ = try await h.runOK("undo")
        #expect(h.editor.timeline.outputColorSpace == .rec709)
        #expect(await h.runRaw("set_project_settings", args: ["outputColorSpace": "p3"]).isError)
    }

    @Test func colorSpaceRoundTripsAndOldTimelinesAreSDR() throws {
        var timeline = Timeline()
        timeline.outputColorSpace = .rec2100HLG
        #expect(try JSONDecoder().decode(Timeline.self, from: JSONEncoder().encode(timeline)).outputColorSpace == .rec2100HLG)
        let legacy = try JSONDecoder().decode(Timeline.self, from: Data(#"{"fps":30,"width":1920,"height":1080,"tracks":[]}"#.utf8))
        #expect(legacy.outputColorSpace == .rec709)
    }

    @Test(arguments: [(16, false), (24, false), (32, true)])
    func wavBitDepthSelectsIntegerOrFloatPCM(depth: Int, float: Bool) {
        let settings = AudioMixdownExporter.writerSettings(for: .wav, wavBitDepth: depth)
        #expect(settings[AVLinearPCMBitDepthKey] as? Int == depth)
        #expect(settings[AVLinearPCMIsFloatKey] as? Bool == float)
    }

    @Test func hdrWriterSettingsTagRec2100ForBothCodecs() {
        let hevc = HDRVideoExporter.videoWriterSettings(size: CGSize(width: 64, height: 64), transfer: .pq, codec: .hevc)
        let prores = HDRVideoExporter.videoWriterSettings(size: CGSize(width: 64, height: 64), transfer: .hlg, codec: .proRes422HQ)
        #expect(hevc[AVVideoCodecKey] as? AVVideoCodecType == .hevc)
        #expect((hevc[AVVideoColorPropertiesKey] as? [String: Any])?[AVVideoTransferFunctionKey] as? String == AVVideoTransferFunction_SMPTE_ST_2084_PQ)
        #expect(prores[AVVideoCodecKey] as? AVVideoCodecType == .proRes422HQ)
        #expect(prores[AVVideoCompressionPropertiesKey] == nil)
    }

    @Test func exportValidatesTargetBitDepthAndHDRCodecs() async {
        let h = harness()
        #expect(await h.runRaw("export_project", args: ["mode": "audio", "codec": "AAC", "bitDepth": 16, "outputPath": "/tmp/x.m4a"]).isError)
        #expect(await h.runRaw("export_project", args: ["mode": "audio", "codec": "WAV", "bitDepth": 20, "outputPath": "/tmp/x.wav"]).isError)
        #expect(await h.runRaw("export_project", args: ["mode": "xml", "target": "resolve", "outputPath": "/tmp/x.xml"]).isError)
        #expect(await h.runRaw("export_project", args: ["mode": "video", "target": "fcp", "outputPath": "/tmp/x.mp4"]).isError)
        h.editor.setOutputColorSpace(.rec2100HLG)
        let refused = await h.runRaw("export_project", args: ["mode": "video", "codec": "H.264", "outputPath": "/tmp/x.mp4"])
        #expect(refused.isError)
        #expect(ToolHarness.textOf(refused).contains("HDR"))
    }
}
