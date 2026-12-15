import Foundation
import Testing
@testable import ManyMotions

@Suite("Masks — editing and undo")
@MainActor
struct MaskEditingTests {
    private func editor(_ clips: [Clip]) -> (EditorViewModel, UndoManager) {
        let editor = EditorViewModel()
        editor.timeline = Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: clips)])
        let undo = UndoManager()
        editor.undo.attach(undo)
        return (editor, undo)
    }

    @Test func shapeMaskAddsAndUndoesAsOneStep() throws {
        let clip = Fixtures.clip(id: "a", start: 0, duration: 60)
        let (editor, undo) = editor([clip])
        let mask = try editor.addShapeMask(clipId: "a", kind: .ellipse)
        #expect(editor.clipFor(id: "a")?.masks?.map(\.id) == [mask.id])
        undo.undo()
        #expect(editor.clipFor(id: "a") == clip)
    }

    @Test func unchangedMaskEditRegistersNoUndo() throws {
        let clip = Fixtures.clip(id: "a", start: 0, duration: 60)
        let (editor, undo) = editor([clip])
        let mask = try editor.addShapeMask(clipId: "a", kind: .rectangle)
        let before = undo.groupingLevel
        try editor.updateMask(clipId: "a", maskId: mask.id) { $0.feather = mask.feather }
        #expect(undo.groupingLevel == before)
        undo.undo()
        #expect(editor.clipFor(id: "a")?.masks == nil)
    }

    @Test func masksRefuseAudioAndUnknownIds() {
        let audio = Fixtures.clip(id: "aud", mediaType: .audio, start: 0, duration: 60)
        let (editor, _) = editor([])
        editor.timeline.tracks = [Fixtures.audioTrack(clips: [audio])]
        #expect(throws: EditorViewModel.MaskEditError.unsupportedClip("aud")) { try editor.addShapeMask(clipId: "aud", kind: .ellipse) }
        #expect(throws: EditorViewModel.MaskEditError.clipNotFound("x")) { try editor.addShapeMask(clipId: "x", kind: .ellipse) }
    }

    @Test func subjectToFrontStacksALinkedCutoutAndReraisesInsteadOfDuplicating() throws {
        var clip = Fixtures.clip(id: "a", start: 10, duration: 60)
        clip.trimStartFrame = 12
        let (editor, undo) = editor([clip])
        let first = try editor.bringSubjectToFront(clipId: "a", atFrame: 20)
        let front = try #require(editor.clipFor(id: first.frontClipId))
        #expect(editor.findClip(id: first.frontClipId)?.trackIndex == 0)
        #expect(front.cutoutOfClipId == "a")
        #expect(front.startFrame == 10 && front.trimStartFrame == 12)
        #expect(front.linkGroupId != nil && front.linkGroupId == editor.clipFor(id: "a")?.linkGroupId)
        #expect(front.masks?.first?.subject?.pass?.seedSeconds == Double(12 + 10) / 30)

        editor.timeline.tracks.insert(Fixtures.videoTrack(id: "titles"), at: 0)
        let second = try editor.bringSubjectToFront(clipId: "a")
        #expect(second.reused && second.frontClipId == first.frontClipId)
        #expect(editor.findClip(id: first.frontClipId)?.trackIndex == 0)
        #expect(editor.timeline.tracks.flatMap(\.clips).filter { $0.cutoutOfClipId == "a" }.count == 1)

        undo.undo()
        undo.undo()
        #expect(editor.timeline.tracks.flatMap(\.clips).allSatisfy { $0.cutoutOfClipId == nil })
    }

    @Test func splitKeepsMaskShapeAnimationContinuous() throws {
        var clip = Fixtures.clip(id: "a", start: 0, duration: 60)
        var mask = ClipMask(kind: .ellipse)
        mask.shapeTrack = KeyframeTrack(keyframes: [
            Keyframe(frame: 0, value: MaskShape(centerX: 0.2)),
            Keyframe(frame: 59, value: MaskShape(centerX: 0.8)),
        ])
        clip.masks = [mask]
        let (left, right) = try #require(EditorViewModel.splitValues(of: clip, atFrame: 30))
        let boundary = clip.masks![0].shapeAt(offset: 30)
        #expect(left.masks?[0].shapeAt(offset: 30) == boundary)
        #expect(right.masks?[0].shapeAt(offset: 0) == boundary)
    }

    @Test func interchangeExportDropsSubjectCutouts() {
        var cutout = Fixtures.clip(id: "front", start: 0, duration: 30)
        cutout.cutoutOfClipId = "a"
        var subjectTrack = Fixtures.videoTrack(clips: [cutout])
        subjectTrack.name = "Subject"
        let timeline = Fixtures.timeline(tracks: [subjectTrack, Fixtures.videoTrack(clips: [Fixtures.clip(id: "a", start: 0, duration: 30)])])
        let stripped = timeline.withoutSubjectCutouts()
        #expect(stripped.tracks.count == 1)
        #expect(stripped.tracks[0].clips.map(\.id) == ["a"])
    }

    @Test func cutoutDrawsWithItsSourcesLookButKeepsItsOwnMasks() {
        var source = Fixtures.clip(id: "a", start: 0, duration: 60)
        source.scaleTrack = KeyframeTrack(keyframes: [Keyframe(frame: 0, value: AnimPair(a: 1, b: 1)), Keyframe(frame: 59, value: AnimPair(a: 1.2, b: 1.2))])
        source.effects = [Effect.make("blur.motion", ["radius": 20])]
        var cutout = Fixtures.clip(id: "front", start: 0, duration: 60)
        cutout.cutoutOfClipId = "a"
        cutout.masks = [ClipMask(kind: .ellipse)]
        let drawn = cutout.cutoutRendering(from: source)
        #expect(drawn.id == "front" && drawn.masks == cutout.masks)
        #expect(drawn.scaleTrack == source.scaleTrack && drawn.effects == source.effects)
    }

    @Test func clipMasksSurviveCoding() throws {
        var clip = Fixtures.clip(id: "a", start: 0, duration: 60)
        clip.masks = [ClipMask(kind: .subject, mode: .effects, inverted: true, effects: [Effect.make("blur.gaussian", ["radius": 12])],
                               subject: SubjectMask(target: .subject, pass: nil, mediaRef: "m"))]
        clip.cutoutOfClipId = "b"
        let decoded = try JSONDecoder().decode(Clip.self, from: JSONEncoder().encode(clip))
        #expect(decoded == clip)
    }
}
