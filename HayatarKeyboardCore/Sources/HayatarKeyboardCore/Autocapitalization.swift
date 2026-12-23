extension Autocapitalization {
    static let sentenceEnds: Set<Character> = [".", "!", "?", "։", "…"]

    func wantsCapital(after beforeCaret: String) -> Bool {
        switch self {
        case .none:
            return false
        case .allCharacters:
            return true
        case .words:
            return beforeCaret.last.map(\.isWhitespace) ?? true
        case .sentences:
            guard let last = beforeCaret.last else { return true }
            if last.isNewline { return true }
            guard last == " " else { return false }
            guard let lastWritten = beforeCaret.last(where: { $0 != " " }) else { return true }
            return lastWritten.isNewline || Self.sentenceEnds.contains(lastWritten)
        }
    }
}
