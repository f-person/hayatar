public enum Edit: Hashable, Sendable {
    /// Replaces the selection when there is one.
    case insert(String)
    /// Each step removes the selection when there is one, else one character before the caret.
    case deleteBackward(Int)
    /// Characters towards the end of the text, negative towards its start, counted from the start of a selection.
    case moveCaret(by: Int)
    /// Widens the selection, or starts one at the caret: by characters before it when negative, after it when
    /// positive. A keyboard has no call that selects, so it holds such a selection as marked text.
    case extendSelection(by: Int)
    /// Removes a selection held as marked text, which a field takes out without the space it takes with a selected word.
    case deleteMarkedSelection
}

public struct DocumentContext: Hashable, Sendable {
    public var beforeCaret: String
    public var selected: String
    public var afterCaret: String

    public init(beforeCaret: String = "", selected: String = "", afterCaret: String = "") {
        self.beforeCaret = beforeCaret
        self.selected = selected
        self.afterCaret = afterCaret
    }

    public var text: String { beforeCaret + selected + afterCaret }
    public var isEmpty: Bool { beforeCaret.isEmpty && selected.isEmpty && afterCaret.isEmpty }

    public func applying(_ edits: [Edit]) -> DocumentContext {
        var result = self
        for edit in edits {
            switch edit {
            case .insert(let text):
                result.selected = ""
                result.beforeCaret += text
            case .deleteBackward(let count):
                for _ in 0..<count {
                    if !result.selected.isEmpty {
                        result.removeSelectionAsTheFieldDoes()
                    } else if !result.beforeCaret.isEmpty {
                        result.beforeCaret.removeLast()
                    }
                }
            case .moveCaret(let characters):
                result.moveCaret(by: characters)
            case .extendSelection(let characters):
                result.extendSelection(by: characters)
            case .deleteMarkedSelection:
                result.selected = ""
            }
        }
        return result
    }

    /// The known text a caret move crosses, counted from the start of a selection.
    private func textCrossed(byCaretMove characters: Int) -> Substring {
        characters < 0 ? beforeCaret.suffix(-characters) : (selected + afterCaret).prefix(characters)
    }

    private mutating func moveCaret(by characters: Int) {
        let crossed = String(textCrossed(byCaretMove: characters))
        afterCaret = selected + afterCaret
        selected = ""
        if characters < 0 {
            beforeCaret.removeLast(crossed.count)
            afterCaret = crossed + afterCaret
        } else {
            afterCaret.removeFirst(crossed.count)
            beforeCaret += crossed
        }
    }

    private mutating func extendSelection(by characters: Int) {
        if characters < 0 {
            let taken = beforeCaret.suffix(-characters)
            selected = String(taken) + selected
            beforeCaret.removeLast(taken.count)
        } else {
            let taken = afterCaret.prefix(characters)
            selected.append(contentsOf: taken)
            afterCaret.removeFirst(taken.count)
        }
    }

    /// The same move as a text field counts it: in UTF-16 units from the end of a selection; characters outside the
    /// known text count as one unit each.
    public func utf16Offset(forCaretMoveBy characters: Int) -> Int {
        let crossed = textCrossed(byCaretMove: characters)
        let units = crossed.utf16.count + (abs(characters) - crossed.count)
        return (characters < 0 ? -units : units) - selected.utf16.count
    }

    /// Whether both are one selection at one place, as far as each shows the text around it: a field shows a
    /// keyboard more or less of that text from one reading to the next.
    func holdsTheSameSelection(as other: DocumentContext) -> Bool {
        selected == other.selected
            && (beforeCaret.hasSuffix(other.beforeCaret) || other.beforeCaret.hasSuffix(beforeCaret))
            && (afterCaret.hasPrefix(other.afterCaret) || other.afterCaret.hasPrefix(afterCaret))
    }

    /// A text field that deletes a selected word between two spaces takes the space before it as well.
    var isSelectionAWordBetweenSpaces: Bool {
        !selected.isEmpty && !selected.contains(where: \.isWhitespace) && beforeCaret.last == " " && afterCaret.first == " "
    }

    private mutating func removeSelectionAsTheFieldDoes() {
        if isSelectionAWordBetweenSpaces {
            beforeCaret.removeLast()
        }
        selected = ""
    }

    /// Armenian question, stress and exclamation marks, which are written inside a word.
    static let marksInsideWords: Set<Character> = ["՞", "՛", "՜"]

    /// The letters right before the caret, with the marks written inside them.
    var wordBeforeCaret: String {
        String(beforeCaret.reversed().prefix { $0.isLetter || Self.marksInsideWords.contains($0) }.reversed())
    }

    /// Characters from the caret back to the start of the word before it, spaces after that word included.
    var lengthOfDeletableWordBeforeCaret: Int {
        var length = 0
        var hasReachedWord = false
        for character in beforeCaret.reversed() {
            if character.isWhitespace {
                if hasReachedWord { break }
            } else {
                hasReachedWord = true
            }
            length += 1
        }
        return length
    }
}
