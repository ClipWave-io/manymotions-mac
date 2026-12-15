import Foundation
import MCP
import Testing
@testable import ManyMotions

@Suite("Scene detection")
@MainActor
struct SceneDetectorTests {
    private func solid(_ bin: Int) -> [Float] {
        var h = [Float](repeating: 0, count: 64)
        h[bin] = 1
        return h
    }

    private func blend(_ a: Int, _ b: Int, _ t: Float) -> [Float] {
        var h = [Float](repeating: 0, count: 64)
        h[a] += 1 - t
        h[b] += t
        return h
    }

    @Test func hardCutIsFoundAtTheFirstFrameOfTheNewShot() {
        let histograms = Array(repeating: solid(0), count: 30) + Array(repeating: solid(63), count: 30)
        let times = (0..<60).map { Double($0) / 30 }
        let cuts = SceneDetector.cuts(histograms: histograms, times: times)
        #expect(cuts.count == 1)
        #expect(cuts.first?.transition == .cut)
        #expect(abs((cuts.first?.seconds ?? 0) - 1.0) < 1e-9)
        #expect((cuts.first?.confidence ?? 0) > 0.9)
    }

    @Test func gradualBlendIsADissolveNotACut() {
        let fade = (0..<30).map { blend(0, 63, Float($0) / 29) }
        let histograms = Array(repeating: solid(0), count: 30) + fade + Array(repeating: solid(63), count: 30)
        let times = (0..<90).map { Double($0) / 30 }
        let cuts = SceneDetector.cuts(histograms: histograms, times: times)
        #expect(cuts.count == 1)
        #expect(cuts.first?.transition == .dissolve)
        #expect((1.0...2.0).contains(cuts.first?.seconds ?? 0))
    }

    @Test func steadyFootageHasNoCuts() {
        let histograms = (0..<60).map { blend(0, 1, Float($0 % 3) * 0.02) }
        #expect(SceneDetector.cuts(histograms: histograms, times: (0..<60).map { Double($0) / 30 }).isEmpty)
    }

    @Test func decodesRealVideoAndFindsEachShot() async throws {
        let url = try await FixtureVideo.write(scenes: [
            .init(rgb: (220, 30, 30), seconds: 1),
            .init(rgb: (30, 30, 220), seconds: 1),
            .init(rgb: (30, 200, 40), seconds: 1),
        ], fps: 10, size: 128)
        defer { try? FileManager.default.removeItem(at: url) }
        let analysis = try await SceneDetector.detect(in: url)
        #expect(analysis.cuts.map(\.transition) == [.cut, .cut])
        #expect(analysis.cuts.map { ($0.seconds * 10).rounded() / 10 } == [1.0, 2.0])
    }

    @Test func timelineModeReportsMainPictureCutsAndSplitUsesThem() async throws {
        let url = try await FixtureVideo.write(scenes: [
            .init(rgb: (220, 30, 30), seconds: 1),
            .init(rgb: (30, 30, 220), seconds: 1),
        ], fps: 10, size: 128)
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = MediaAsset(id: UUID().uuidString, url: url, type: .video, name: "shots", duration: 2)
        let clip = Fixtures.clip(id: "shots", mediaRef: asset.id, start: 0, duration: 60)
        let h = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [clip])]))
        h.editor.mediaAssets.append(asset)
        h.editor.undo.attach(UndoManager())

        let media = try await h.runOK("detect_scenes", args: ["mediaRef": asset.id]) as? [String: Any]
        #expect((media?["cuts"] as? [[String: Any]])?.count == 1)
        let timeline = try await h.runOK("detect_scenes", args: [:]) as? [String: Any]
        let cut = try #require((timeline?["cuts"] as? [[String: Any]])?.first)
        #expect(cut["frame"] as? Int == 30)
        #expect(cut["clipId"] as? String == "shots")

        let analysis = try await SceneDetector.analysis(for: url, mediaRef: asset.id)
        #expect(h.editor.splitAtSceneCuts(clipId: "shots", analysis: analysis) == 1)
        #expect(h.editor.timeline.tracks[0].clips.map(\.startFrame) == [0, 30])
    }
}
