import Foundation
import Testing
@testable import ManyMotions

@Suite("Playhead edits, source marks, and timeline navigation")
@MainActor
struct PlayheadEditsTests {
    private func makeEditor(linked: Bool = false) -> (EditorViewModel, UndoManager) {
        let editor = EditorViewModel()
        var a = Fixtures.clip(id: "a", start: 0, duration: 60, trimEnd: 100)
        var tracks = [Fixtures.videoTrack(clips: [a, Fixtures.clip(id: "b", mediaRef: "media-2", start: 60, duration: 30)])]
        if linked {
            a.linkGroupId = "g"
            tracks[0].clips[0] = a
            var audio = Fixtures.clip(id: "a-audio", mediaType: .audio, start: 0, duration: 60, trimEnd: 100)
            audio.linkGroupId = "g"
            tracks.append(Fixtures.audioTrack(clips: [audio]))
        }
        editor.timeline = Fixtures.timeline(tracks: tracks)
        let manager = UndoManager()
        editor.undo.attach(manager)
        return (editor, manager)
    }

    @Test func rippleTrimStartClosesTheGapAndMovesThePlayheadToTheEdit() {
        let (editor, manager) = makeEditor()
        let before = editor.timeline
        editor.selectedClipIds = ["a"]
        editor.currentFrame = 20
        editor.rippleTrimStartToPlayhead()
        #expect(editor.clipFor(id: "a")?.startFrame == 0)
        #expect(editor.clipFor(id: "a")?.durationFrames == 40)
        #expect(editor.clipFor(id: "a")?.trimStartFrame == 20)
        #expect(editor.clipFor(id: "b")?.startFrame == 40)
        #expect(editor.currentFrame == 0)
        manager.undo()
        #expect(editor.timeline == before)
    }

    @Test func rippleTrimEndUsesTheClipUnderThePlayheadWithoutSelection() {
        let (editor, _) = makeEditor()
        editor.currentFrame = 25
        editor.rippleTrimEndToPlayhead()
        #expect(editor.clipFor(id: "a")?.durationFrames == 25)
        #expect(editor.clipFor(id: "b")?.startFrame == 25)
    }

    @Test func rippleTrimCarriesLinkedAudio() {
        let (editor, _) = makeEditor(linked: true)
        editor.selectedClipIds = ["a", "a-audio"]
        editor.currentFrame = 30
        editor.rippleTrimEndToPlayhead()
        #expect(editor.clipFor(id: "a")?.durationFrames == 30)
        #expect(editor.clipFor(id: "a-audio")?.durationFrames == 30)
    }

    @Test func gapTrimKeepsFollowersInPlace() {
        let (editor, _) = makeEditor()
        editor.selectedClipIds = ["a"]
        editor.currentFrame = 20
        editor.trimStartToPlayhead()
        #expect(editor.clipFor(id: "a")?.startFrame == 20)
        #expect(editor.clipFor(id: "b")?.startFrame == 60)
    }

    @Test func sourceMarksTargetTheActiveSourceTab() throws {
        let editor = EditorViewModel()
        let asset = MediaAsset(id: "src", url: URL(fileURLWithPath: "/tmp/src.mov"), type: .video, name: "src", duration: 10)
        editor.mediaAssets = [asset]
        editor.openPreviewTab(for: asset)
        #expect(editor.activeSourceAssetId == "src")
        editor.markSourceIn(atFrame: 30)
        editor.markSourceOut(atFrame: 90)
        let segment = try #require(editor.markedSourceSegment(assetId: "src"))
        #expect(segment == 1.0...3.0)
        editor.markSourceIn(atFrame: 120)
        #expect(editor.sourceMarks["src"] == SourceMarks(inFrame: 120, outFrame: nil))
        #expect(editor.markedSourceSegment(assetId: "src") == 4.0...10.0)
        editor.clearSourceMarks()
        #expect(editor.markedSourceSegment(assetId: "src") == nil)
        editor.selectPreviewTab(id: PreviewTab.timeline.id)
        #expect(editor.activeSourceAssetId == nil)
    }

    @Test func zoomToFitUsesTheFitAllScale() {
        let (editor, _) = makeEditor()
        editor.timelineVisibleWidth = 900
        editor.zoomScale = Zoom.max
        editor.zoomToFitTimeline()
        #expect(editor.zoomScale == editor.minZoomScale)
        #expect(editor.timelineScrollRestoreX == 0)
    }
}
