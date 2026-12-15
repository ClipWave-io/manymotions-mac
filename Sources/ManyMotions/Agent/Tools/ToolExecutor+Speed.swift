import Foundation

fileprivate struct EditSpeedInput: DecodableToolArgs {
    struct Point: DecodableToolArgs {
        let position: Double
        let rate: Double?
        let rateBefore: Double?
        let rateAfter: Double?
        let curveAfter: String?
        static let allowedKeys: Set<String> = ["position", "rate", "rateBefore", "rateAfter", "curveAfter"]
    }

    let clipId: String
    let action: String
    let rate: Double?
    let points: [Point]?
    let preset: String?
    let smoothSlowMotion: Bool?
    static let allowedKeys: Set<String> = ["clipId", "action", "rate", "points", "preset", "smoothSlowMotion"]
}

extension ToolExecutor {
    // MARK: edit_speed

    func editSpeed(_ editor: EditorViewModel, _ args: [String: Any]) throws -> ToolResult {
        let input: EditSpeedInput = try decodeToolArgs(args, path: "edit_speed")
        for (index, raw) in ((args["points"] as? [Any]) ?? []).enumerated() {
            if let point = raw as? [String: Any] {
                try validateUnknownKeys(point, allowed: EditSpeedInput.Point.allowedKeys, path: "points[\(index)]")
            }
        }
        let ramp = try Self.speedRamp(for: input)
        let clipIds = [input.clipId]
        guard let clip = editor.clipFor(id: input.clipId) else { throw ToolError("Clip not found: \(input.clipId)") }
        if editor.refusesMulticamRetime(clipIds: clipIds, quiet: true) {
            throw ToolError("Refused: changing this clip's speed would slip a multicam clip out of sync with its group.")
        }
        guard !editor.speedRampTargets(for: clipIds).retimable.isEmpty else {
            throw ToolError("Clip \(input.clipId) can't be retimed (text, images, and nested timelines keep their speed).")
        }
        if input.smoothSlowMotion != nil, clip.mediaType != .video {
            throw ToolError("smoothSlowMotion only applies to video clips.")
        }
        let snapshot = timelineSnapshot(editor)
        var receipt = EditorViewModel.SpeedRampReceipt()
        var smoothChanged: [String] = []
        editor.undo.perform("Change Speed (Agent)") {
            receipt = editor.setSpeedRamp(ramp, clipIds: clipIds, actionName: "Change Speed (Agent)")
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
                row["speedCurve"] = Self.speedCurveRows(ramp)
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

    private static func speedRamp(for input: EditSpeedInput) throws -> SpeedRamp {
        func uniform(_ rate: Double) throws -> SpeedRamp {
            do { return try SpeedRamp.uniform(rate) } catch { throw ToolError("rate: \(error.description)") }
        }
        switch input.action {
        case "reset":
            guard input.rate == nil, input.points == nil, input.preset == nil else {
                throw ToolError("reset takes no rate, points, or preset.")
            }
            return try uniform(1)
        case "uniform":
            guard let rate = input.rate, input.points == nil, input.preset == nil else {
                throw ToolError("uniform requires 'rate' and takes no points or preset.")
            }
            return try uniform(rate)
        case "curve":
            guard input.rate == nil, (input.points == nil) != (input.preset == nil) else {
                throw ToolError("curve requires exactly one of 'points' or 'preset'.")
            }
            if let raw = input.preset {
                guard let preset = SpeedRampPreset(rawValue: raw) else {
                    throw ToolError("Unknown preset '\(raw)'. Valid: \(SpeedRampPreset.allCases.map(\.rawValue).joined(separator: ", ")).")
                }
                return preset.ramp
            }
            let rows = input.points ?? []
            guard rows.count >= 2 else { throw ToolError("points: a curve needs at least 2 points.") }
            guard rows.first?.position == 0, rows.last?.position == 1 else {
                throw ToolError("points: the first position must be exactly 0 and the last exactly 1.")
            }
            let points = try rows.enumerated().map { index, row -> SpeedRamp.Point in
                let path = "points[\(index)]"
                let split = row.rateBefore != nil || row.rateAfter != nil
                guard (row.rate != nil) != split, !split || (row.rateBefore != nil && row.rateAfter != nil) else {
                    throw ToolError("\(path): pass 'rate', or both 'rateBefore' and 'rateAfter'.")
                }
                if index > 0, row.position <= rows[index - 1].position {
                    throw ToolError("\(path): positions must be strictly increasing.")
                }
                var curve: SpeedRamp.Curve?
                if let raw = row.curveAfter {
                    guard index < rows.count - 1 else { throw ToolError("\(path): omit curveAfter on the final point.") }
                    guard let parsed = SpeedRamp.Curve(rawValue: raw) else {
                        throw ToolError("\(path): curveAfter must be one of \(SpeedRamp.Curve.allCases.map(\.rawValue).joined(separator: ", ")).")
                    }
                    curve = parsed
                } else if index < rows.count - 1 {
                    curve = .smooth
                }
                return SpeedRamp.Point(
                    position: row.position,
                    speed: row.rate ?? row.rateAfter ?? 1,
                    speedBefore: split ? row.rateBefore : nil,
                    curve: curve == .linear ? nil : curve
                )
            }
            do { return try SpeedRamp(validating: points) } catch { throw ToolError("points: \(error.description)") }
        default:
            throw ToolError("action must be one of: uniform, curve, reset.")
        }
    }

    static func speedCurveRows(_ ramp: SpeedRamp) -> [[String: Any]] {
        ramp.points.map { point in
            var row: [String: Any] = ["position": (point.position * 1000).rounded() / 1000]
            if let before = point.speedBefore {
                row["rateBefore"] = before
                row["rateAfter"] = point.speed
            } else {
                row["rate"] = point.speed
            }
            if let curve = point.curve { row["curveAfter"] = curve.rawValue }
            return row
        }
    }
}
