import Foundation

/// Timing checks: titles land with the words or beats they belong to, never mid-word, never lingering over unrelated speech.
extension EditReview {
    struct SpokenWord: Sendable {
        let text: String
        let start: Int
        let end: Int
    }

    /// Spoken words from caption clips' word timings (clip-relative), used when no transcript session is at hand.
    static func captionWords(in timeline: Timeline) -> [SpokenWord] {
        var words: [SpokenWord] = []
        for track in timeline.tracks where track.type == .video && !track.hidden {
            for clip in track.clips where clip.mediaType == .text && clip.captionGroupId != nil {
                guard let timings = clip.wordTimings, !timings.isEmpty else {
                    words.append(SpokenWord(text: clip.textContent ?? "", start: clip.startFrame, end: clip.endFrame))
                    continue
                }
                for t in timings {
                    words.append(SpokenWord(text: t.text, start: clip.startFrame + t.startFrame, end: clip.startFrame + t.endFrame))
                }
            }
        }
        return words.sorted { $0.start < $1.start }
    }

    private static func keywords(_ s: String) -> [String] {
        s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count >= 3 }
    }

    /// Where the title's words are spoken: the start frame of the best run of matching words, if three quarters match.
    static func spokenAt(_ title: String, in words: [SpokenWord], near frame: Int) -> Int? {
        let keys = keywords(title)
        guard !keys.isEmpty else { return nil }
        let spoken = words.map { keywords($0.text).first ?? "" }
        var best: (score: Int, start: Int)?
        for (i, w) in spoken.enumerated() where w == keys[0] || keys.contains(w) {
            let window = spoken[i..<min(spoken.count, i + keys.count + 3)]
            let hits = Set(keys).filter { window.contains($0) }.count
            guard hits * 4 >= keys.count * 3 else { continue }
            let start = words[i].start
            if best == nil || hits > best!.score || (hits == best!.score && abs(start - frame) < abs(best!.start - frame)) {
                best = (hits, start)
            }
        }
        return best?.start
    }

    static func timingIssues(timeline: Timeline, words: [SpokenWord], beats: [Int]) -> (payload: [String: Any], issues: [Issue]) {
        let fps = max(1, timeline.fps)
        let tolerance = fps / 2
        var issues: [Issue] = []
        var checked = 0
        var onTime = 0
        var titles: [Clip] = []
        for track in timeline.tracks where track.type == .video && !track.hidden {
            titles += track.clips.filter { $0.mediaType == .text && $0.captionGroupId == nil }
        }
        titles.sort { $0.startFrame < $1.startFrame }
        func say(_ clip: Clip) -> String { "\"\((clip.textContent ?? "").replacingOccurrences(of: "\n", with: " ").prefix(40))\"" }
        func secs(_ f: Int) -> String { String(format: "%.2fs", Double(f) / Double(fps)) }

        for clip in titles {
            let text = clip.textContent ?? ""
            // The opening hook and an end card after the last word may echo speech on purpose.
            let isBookend = clip.startFrame < fps || clip.startFrame >= (words.last?.end ?? 0)
            if !words.isEmpty, !isBookend, let said = spokenAt(text, in: words, near: clip.startFrame) {
                checked += 1
                let offset = clip.startFrame - said
                if abs(offset) > tolerance {
                    issues.append(Issue(
                        kind: "text_off_speech", frame: clip.startFrame, clipId: clip.id,
                        detail: "\(say(clip)) appears at \(secs(clip.startFrame)) but those words are spoken at \(secs(said)) (\(offset > 0 ? "late" : "early") by \(secs(abs(offset)))).",
                        fix: "Move it to start at frame \(said) (within a few frames of the first word) and end when the thought ends."
                    ))
                } else {
                    onTime += 1
                }
            }
            if let word = words.first(where: { $0.start + 3 < clip.startFrame && clip.startFrame < $0.end - 2 }) {
                issues.append(Issue(
                    kind: "starts_mid_word", frame: clip.startFrame, clipId: clip.id,
                    detail: "\(say(clip)) pops in at \(secs(clip.startFrame)) in the middle of the spoken word \"\(word.text)\" (\(word.start)–\(word.end)).",
                    fix: "Start it on a word boundary: frame \(word.start) or \(word.end)."
                ))
            }
            let wordCount = max(1, text.split(whereSeparator: \.isWhitespace).count)
            let readSeconds = 1.5 + 0.45 * Double(wordCount)
            let seconds = Double(clip.durationFrames) / Double(fps)
            let speechUnder = words.filter { $0.end > clip.startFrame && $0.start < clip.endFrame }
            let speechSeconds = Double(speechUnder.reduce(0) { $0 + min($1.end, clip.endFrame) - max($1.start, clip.startFrame) }) / Double(fps)
            if seconds > max(4, readSeconds * 1.8), speechSeconds > 2 {
                issues.append(Issue(
                    kind: "title_lingers", frame: clip.startFrame, clipId: clip.id,
                    detail: "\(say(clip)) stays \(String(format: "%.1f", seconds)) s while \(String(format: "%.1f", speechSeconds)) s of other speech plays under it.",
                    fix: "End it when its thought ends (about \(String(format: "%.1f", readSeconds)) s), or tie it to the line it belongs to."
                ))
            }
        }

        var payload: [String: Any] = ["titles": titles.count, "speechWords": words.count]
        if checked > 0 { payload["titlesOnSpeech"] = "\(onTime)/\(checked)" }
        if words.isEmpty, !beats.isEmpty, !titles.isEmpty {
            let snap = max(2, Int((Double(fps) * 0.07).rounded()))
            let off = titles.filter { t in !beats.contains { abs($0 - t.startFrame) <= snap } }
            payload["titlesOnBeat"] = "\(titles.count - off.count)/\(titles.count)"
            if Double(off.count) / Double(titles.count) > 0.4 {
                issues.append(Issue(
                    kind: "text_off_beat", frame: off.first?.startFrame, clipId: off.first?.id,
                    detail: "\(off.count) of \(titles.count) titles start off the music's beats (first at \(secs(off.first?.startFrame ?? 0))).",
                    fix: "Start each title on a beat or downbeat (detect_beats → timeline frames)."
                ))
            }
        }
        return (payload, Array(issues.prefix(8)))
    }
}
