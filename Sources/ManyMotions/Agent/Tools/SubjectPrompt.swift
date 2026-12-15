import Foundation

/// Maps a short mask prompt ("person", "the man, the woman") onto the on-device Vision targets.
enum SubjectPrompt {
    struct Resolution: Equatable {
        let target: SubjectMask.Target
        /// Set when the prompt names something Vision can only approximate.
        let note: String?
    }

    private static let personWords: Set<String> = [
        "person", "people", "persons", "man", "men", "woman", "women", "guy", "girl", "boy", "lady", "kid", "kids",
        "child", "children", "human", "humans", "speaker", "host", "presenter", "creator", "dancer", "model",
        "face", "he", "she", "him", "her", "someone", "everyone",
    ]
    private static let subjectWords: Set<String> = ["subject", "main subject", "foreground", "object", "product", "everything"]

    static func resolve(_ prompt: String?, hasPoints: Bool) throws -> Resolution {
        guard let prompt = prompt?.trimmingCharacters(in: .whitespacesAndNewlines), !prompt.isEmpty else {
            guard hasPoints else {
                throw ToolError("manage_masks: magic masks need a prompt (e.g. \"person\") or points")
            }
            return Resolution(target: .subject, note: nil)
        }
        let phrases = prompt.lowercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let kinds = phrases.map(classify)
        if kinds.allSatisfy({ $0 == .person }) { return Resolution(target: .person, note: nil) }
        if kinds.allSatisfy({ $0 != nil }) { return Resolution(target: .subject, note: nil) }
        // TODO: route arbitrary object prompts to the ManyMotions server segmenter (a /generations kind) once it exists.
        return Resolution(
            target: .subject,
            note: "On-device masks segment people and foreground subjects; \"\(prompt)\" was masked as the foreground subject. Pass points to pick one object."
        )
    }

    private static func classify(_ phrase: String) -> SubjectMask.Target? {
        let words = phrase.split(whereSeparator: { !$0.isLetter }).map(String.init)
        if words.contains(where: personWords.contains) { return .person }
        if subjectWords.contains(phrase) || words.contains(where: subjectWords.contains) { return .subject }
        return nil
    }
}
