/// A change to the text before the caret: characters taken away from its end, then text added.
public struct TextEdit: Hashable, Sendable {
    public var deletions: Int
    public var insertion: String

    public init(deletions: Int = 0, insertion: String = "") {
        self.deletions = deletions
        self.insertion = insertion
    }

    public var isEmpty: Bool { deletions == 0 && insertion.isEmpty }
}

/// Writes dictated words into a field while they are spoken. The words the recogniser may still change stand in
/// the field too, and each new reading of them changes only where it differs from what stands there.
/// Heard text comes with a space before every word; the first one is dropped where the field's text does not go on.
public struct DictationWriter: Sendable {
    /// What this writer has put in the field and may still change, as it stands there.
    public private(set) var unfinished = ""

    public init() {}

    /// The recogniser's current reading of the words it has not settled.
    public mutating func show(unfinished heard: String, after beforeCaret: String) -> TextEdit {
        write(heard, after: beforeCaret, settles: false)
    }

    /// Words the recogniser will not change any more, in the place of the unfinished ones.
    public mutating func settle(_ heard: String, after beforeCaret: String) -> TextEdit {
        write(heard, after: beforeCaret, settles: true)
    }

    private mutating func write(_ heard: String, after beforeCaret: String, settles: Bool) -> TextEdit {
        // A field that no longer ends with the unfinished words was edited by the writer of the text: they are theirs now.
        if !stands(unfinished, atTheEndOf: beforeCaret) { unfinished = "" }
        let kept = beforeCaret.dropLast(min(unfinished.count, beforeCaret.count))
        let continuesText = kept.last.map { !$0.isWhitespace } ?? false
        let text = continuesText ? heard : String(heard.drop(while: { $0 == " " }))
        let shared = zip(unfinished, text).prefix(while: { $0 == $1 }).count
        let edit = TextEdit(deletions: unfinished.count - shared, insertion: String(text.dropFirst(shared)))
        unfinished = settles ? "" : text
        return edit
    }

    /// A field reports only the end of a long text, which may be less than the unfinished words.
    private func stands(_ words: String, atTheEndOf beforeCaret: String) -> Bool {
        beforeCaret.hasSuffix(words) || (!beforeCaret.isEmpty && beforeCaret.count < words.count && words.hasSuffix(beforeCaret))
    }
}
