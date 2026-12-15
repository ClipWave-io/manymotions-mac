import Foundation

fileprivate struct SetSpeedRampInput: DecodableToolArgs {
    let clipIds: [String]
    let preset: String?
    let points: [[Double]]?
    let clear: Bool?
    let smoothSlowMotion: Bool?
    static let allowedKeys: Set<String> = ["clipIds", "preset", "points", "clear", "smoothSlowMotion"]
}

extension ToolExecutor {
    // MARK: set_speed_ramp

    func setSpeedRamp(_ editor: EditorViewModel, _ args: [String: Any]) throws -> ToolResult {
        let input: SetSpeedRampInput = try decodeToolArgs(args, path: "set_speed_ramp")
        var seen = Set<String>()
        let clipIds = input.clipIds.filter { seen.insert($0).inserted }
        guard !clipIds.isEmpty else { throw ToolError("Provide a non-empty 'clipIds' array") }
        let curveModes = [input.preset != nil, input.points != nil, input.clear == true].filter { $0 }.count
        guard curveModes <= 1 else {
            throw ToolError("Pass only one of 'preset', 'points', or 'clear'")
        }
        guard curveModes == 1 || input.smoothSlowMotion != nil else {
            throw ToolError("Pass 'preset', 'points', or 'clear', and/or 'smoothSlowMotion'")
        }
        for id in clipIds where editor.clipFor(id: id) == nil {
            throw ToolError("Clip not found: \(id)")
        }

        var ramp: SpeedRamp?
        if let raw = input.preset {
            guard let preset = SpeedRampPreset(rawValue: raw) else {
                throw ToolError("Unknown preset '\(raw)'. Valid: \(SpeedRampPreset.allCases.map(\.rawValue).joined(separator: ", "))")
            }
            ramp = preset.ramp
        } else if let rows = input.points {
            let points = try rows.enumerated().map { index, row in
                guard row.count == 2 else {
                    throw ToolError("points[\(index)]: expected [position, speed]")
                }
                return SpeedRamp.Point(position: row[0], speed: row[1])
            }
            do {
                ramp = try SpeedRamp(validating: points)
            } catch {
                throw ToolError("points: \(error.description)")
            }
        }
        let changesCurve = curveModes == 1
        if changesCurve {
            if editor.refusesMulticamRetime(clipIds: clipIds, quiet: true) {
                throw ToolError("Speed ramps would slip a multicam clip out of sync with its group.")
            }
            let targets = editor.speedRampTargets(for: clipIds)
            if targets.retimable.isEmpty {
                throw ToolError("None of these clips can be retimed (text, images, and nested timelines keep their speed).")
            }
        }
        if input.smoothSlowMotion != nil,
           !clipIds.contains(where: { editor.clipFor(id: $0)?.mediaType == .video }) {
            throw ToolError("smoothSlowMotion only applies to video clips")
        }

        let snapshot = timelineSnapshot(editor)
        var receipt = EditorViewModel.SpeedRampReceipt()
        var smoothChanged: [String] = []
        editor.undo.perform("Speed Ramp (Agent)") {
            if changesCurve {
                receipt = editor.setSpeedRamp(ramp, clipIds: clipIds, actionName: "Speed Ramp (Agent)")
            }
            if let smooth = input.smoothSlowMotion {
                smoothChanged = editor.setSmoothSlowMotion(smooth, clipIds: clipIds)
            }
        }

        let reported = Array(Set(clipIds + receipt.changedClipIds + receipt.unchangedClipIds)).sorted()
        let clips: [[String: Any]] = reported.compactMap { id in
            guard let clip = editor.clipFor(id: id) else { return nil }
            var row: [String: Any] = [
                "id": id,
                "startFrame": clip.startFrame,
                "durationFrames": clip.durationFrames,
                "averageSpeed": (clip.speed * 1000).rounded() / 1000,
            ]
            if let ramp = clip.speedRamp {
                row["points"] = ramp.points.map { [($0.position * 1000).rounded() / 1000, $0.speed] }
            }
            if clip.mediaType == .video {
                row["smoothSlowMotion"] = editor.smoothSlowMotionStatus(for: clip).agentValue
            }
            return row
        }
        var notes: [String] = []
        if !receipt.skippedClipIds.isEmpty {
            notes.append("Skipped clips that can't be retimed: \(receipt.skippedClipIds.joined(separator: ", ")).")
        }
        if input.smoothSlowMotion == true {
            notes.append("Smooth slow motion renders interpolated frames in the background (\(SmoothSlowMotion.method.rawValue)); until it is ready, playback and export use the original frames.")
        }
        let changed = !receipt.changedClipIds.isEmpty || !smoothChanged.isEmpty
        return mutationResult(
            editor,
            since: snapshot,
            touched: receipt.changedClipIds + smoothChanged,
            extra: ["changed": changed, "clips": clips],
            notes: notes
        )
    }
}
