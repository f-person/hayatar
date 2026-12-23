public enum Edit: Hashable, Sendable {
    /// Replaces the selection when there is one.
    case insert(String)
    /// Each step removes the selection when there is one, else one character before the caret.
    case deleteBackward(Int)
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
            }
        }
        return result
    }

    /// A text field that deletes a selected word between two spaces takes one of the spaces with it.
    private mutating func removeSelectionAsTheFieldDoes() {
        let isWholeWord = !selected.contains(where: \.isWhitespace)
        if isWholeWord, beforeCaret.last == " ", afterCaret.first == " " {
            beforeCaret.removeLast()
        }
        selected = ""
    }

    /// Characters from the caret back to the start of the word before it, spaces after that word included.
    var lengthOfWordBeforeCaret: Int {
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
