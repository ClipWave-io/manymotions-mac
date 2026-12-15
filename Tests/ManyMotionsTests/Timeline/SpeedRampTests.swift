import Foundation
import Testing
@testable import ManyMotions

@Suite("Speed ramps")
struct SpeedRampTests {
    private func ramp(_ pairs: [(Double, Double)]) throws -> SpeedRamp {
        try SpeedRamp(validating: pairs.map { SpeedRamp.Point(position: $0.0, speed: $0.1) })
    }

    @Test func validationPinsEndsAndSortsPoints() throws {
        let r = try ramp([(0.7, 2), (0.3, 0.5)])
        #expect(r.points.map(\.position) == [0, 0.3, 0.7, 1])
        #expect(r.points.first?.speed == 0.5)
        #expect(r.points.last?.speed == 2)
    }

    @Test(arguments: [
        [(0.0, 1.0)],
        [(0.0, 0.0), (1.0, 1.0)],
        [(0.0, 1.0), (1.5, 1.0)],
        [(0.5, 1.0), (0.5, 2.0)],
        [(0.0, 11.0), (1.0, 1.0)],
    ])
    func validationRejectsMalformedCurves(_ pairs: [(Double, Double)]) {
        #expect(throws: SpeedRamp.ValidationError.self) { try ramp(pairs) }
    }

    @Test func integralOfLinearRampIsTrapezoid() throws {
        let r = try ramp([(0, 1), (1, 3)])
        #expect(abs(r.averageSpeed - 2) < 1e-12)
        #expect(abs(r.integral(to: 0.5) - 0.75) < 1e-12)
        #expect(abs(r.position(forIntegral: 0.75) - 0.5) < 1e-9)
    }

    @Test func segmentKeepsSpeedsAndRenormalizes() throws {
        let r = try ramp([(0, 1), (1, 3)])
        let half = r.segment(from: 0.5, to: 1)
        #expect(half.points.map(\.position) == [0, 1])
        #expect(abs(half.points[0].speed - 2) < 1e-12)
        #expect(half.points[1].speed == 3)
    }

    @Test func presetsAreValidAndDistinct() {
        let ramps = SpeedRampPreset.allCases.map(\.ramp)
        #expect(Set(ramps).count == ramps.count)
        #expect(ramps.allSatisfy { !$0.isUniform })
    }

    @Test func applyingRampKeepsSourceSpanAndSetsAverageSpeed() throws {
        var clip = Fixtures.clip(start: 0, duration: 120, trimEnd: 30)
        let total = clip.sourceDurationFrames
        clip.applySpeedRamp(try ramp([(0, 0.5), (1, 0.5)]).scaled(by: 1))
        #expect(clip.speedRamp == nil)
        #expect(clip.durationFrames == 240)
        clip.applySpeedRamp(SpeedRampPreset.bulletTime.ramp)
        #expect(clip.speedRamp == SpeedRampPreset.bulletTime.ramp)
        #expect(abs(clip.speed - SpeedRampPreset.bulletTime.ramp.averageSpeed) < 1e-12)
        #expect(abs(clip.sourceDurationFrames - total) <= 1)
    }

    @Test func retimeSegmentsCoverClipAndSourceMonotonically() throws {
        var clip = Fixtures.clip(start: 10, duration: 90)
        clip.applySpeedRamp(SpeedRampPreset.montage.ramp)
        let segments = clip.retimeSegments()
        #expect(segments.first?.timelineStart == 0)
        #expect(segments.last?.timelineEnd == clip.durationFrames)
        for (a, b) in zip(segments, segments.dropFirst()) {
            #expect(a.timelineEnd == b.timelineStart)
            #expect(abs(a.sourceEnd - b.sourceStart) < 1e-9)
        }
        #expect(segments.allSatisfy { $0.sourceEnd > $0.sourceStart })
        let consumed = segments.last?.sourceEnd ?? 0
        #expect(abs(consumed - Double(clip.durationFrames) * clip.speed) < 1e-6)
    }

    @Test func splitKeepsEachSideOnTheSameSourceFrames() throws {
        var clip = Fixtures.clip(start: 0, duration: 100, trimStart: 12, trimEnd: 40)
        clip.applySpeedRamp(try ramp([(0, 0.5), (1, 2)]))
        let splitOffset = clip.durationFrames / 3
        let sourceAtSplit = clip.trimStartFrame + Int(clip.sourceOffset(atTimelineOffset: Double(splitOffset)).rounded())
        let (left, right) = try #require(EditorViewModel.splitValues(of: clip, atFrame: splitOffset))
        #expect(right.trimStartFrame == sourceAtSplit)
        #expect(left.trimStartFrame == clip.trimStartFrame)
        #expect(abs((left.sourceDurationFrames) - clip.sourceDurationFrames) <= 1)
        #expect(abs(right.speed(atTimelineOffset: 0) - clip.speed(atTimelineOffset: Double(splitOffset))) < 1e-9)
        #expect(abs(left.speed(atTimelineOffset: Double(left.durationFrames)) - right.speed(atTimelineOffset: 0)) < 1e-9)
    }

    @Test func timelineFrameFromSourceSecondsFollowsCurve() throws {
        var clip = Fixtures.clip(start: 30, duration: 60)
        clip.applySpeedRamp(try ramp([(0, 1), (1, 3)]))
        let offset = Double(clip.durationFrames) / 2
        let sourceSeconds = clip.sourceOffset(atTimelineOffset: offset) / 30
        let frame = try #require(clip.timelineFrame(sourceSeconds: sourceSeconds, fps: 30))
        #expect(abs(frame - (clip.startFrame + Int(offset))) <= 1)
    }

    @Test func averageSpeedEditScalesRampShape() throws {
        var clip = Fixtures.clip(start: 0, duration: 100)
        clip.applySpeedRamp(try ramp([(0, 1), (1, 2)]))
        clip.setAverageSpeed(clip.speed * 2)
        #expect(clip.speedRamp?.points.map(\.speed) == [2, 4])
        #expect(abs(clip.speed - 3) < 1e-12)
    }

    @Test func rampedClipRoundTripsThroughCodable() throws {
        var clip = Fixtures.clip(start: 0, duration: 100)
        clip.applySpeedRamp(SpeedRampPreset.hero.ramp)
        clip.smoothSlowMotion = true
        let decoded = try JSONDecoder().decode(Clip.self, from: JSONEncoder().encode(clip))
        #expect(decoded == clip)
    }

    private var easedSplitRamp: SpeedRamp {
        get throws {
            try SpeedRamp(validating: [
                .init(position: 0, speed: 2, curve: .smooth),
                .init(position: 0.4, speed: 0.5, speedBefore: 1, curve: .easeOut),
                .init(position: 1, speed: 3),
            ])
        }
    }

    @Test(arguments: [0.1, 0.4, 0.55, 0.9, 1.0])
    func easedIntegralMatchesNumericIntegration(position: Double) throws {
        let ramp = try easedSplitRamp
        let steps = 20_000
        var numeric = 0.0
        for i in 0..<steps {
            let x = (Double(i) + 0.5) / Double(steps) * position
            numeric += ramp.speed(at: x) * position / Double(steps)
        }
        #expect(abs(ramp.integral(to: position) - numeric) < 1e-4)
    }

    @Test func splitPointJumpsBetweenItsTwoRates() throws {
        let ramp = try easedSplitRamp
        #expect(abs(ramp.speed(at: 0.4 - 1e-9) - 1) < 1e-6)
        #expect(ramp.speed(at: 0.4) == 1)
        #expect(abs(ramp.speed(at: 0.4 + 1e-9) - 0.5) < 1e-6)
    }

    @Test func segmentOfAnEasedCurveKeepsItsSpeedsAndConsumption() throws {
        let ramp = try easedSplitRamp
        let part = ramp.segment(from: 0.2, to: 0.7)
        for u in stride(from: 0.0, through: 1.0, by: 0.05) {
            #expect(abs(part.speed(at: u) - ramp.speed(at: 0.2 + 0.5 * u)) < 0.08)
        }
        let consumed = (ramp.integral(to: 0.7) - ramp.integral(to: 0.2)) / 0.5
        #expect(abs(part.averageSpeed - consumed) < 0.01)
    }

    @Test func easedPointsRoundTripThroughCodable() throws {
        let ramp = try easedSplitRamp
        let decoded = try JSONDecoder().decode(SpeedRamp.self, from: JSONEncoder().encode(ramp))
        #expect(decoded == ramp)
    }
}
