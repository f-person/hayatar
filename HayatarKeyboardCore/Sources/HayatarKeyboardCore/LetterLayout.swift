public enum LetterLayout: CaseIterable, Sendable {
    case phonetic
    case western
    case hmQwerty
    case typewriter

    /// Four rows; the last one sits between shift and delete.
    public var letterRows: [[String]] {
        let rows: [String]
        switch self {
        case .phonetic:
            rows = ["էթփձջրչճժծ", "քոեռտըւիօպ", "ասդֆգհյկլխ", "զղցվբնմշ"]
        case .western:
            rows = ["«»ձյ-՛՜՞՚օռժ", "խվէրդեըիոբչջ", "աստֆկհճքլթփ", "զցգւպնմշղծ"]
        case .hmQwerty:
            rows = ["1234567890", "ճւերտյւիոպ", "ասդֆգհձկլ", "զխծվբնմ"]
        case .typewriter:
            rows = ["՝ֆձ֊՞․՛)օէղ", "ճփբսմուկըթծց»", "ջվգեանիտհպր", "ժդչյզլքխշռ"]
        }
        return rows.map { $0.map(String.init) }
    }

    /// The one character a held letter gives, shown small in the corner of its key.
    func hint(forLetter letter: String) -> String? {
        singleHeldAlternative[letter]
    }

    func heldAlternatives(forLetter letter: String) -> [String] {
        if let single = hint(forLetter: letter) { return [single] }
        if letter == "ւ" { return ["ւ", "ու", "եւ", "աւ", "իւ", "ըւ"] }
        return []
    }

    private var singleHeldAlternative: [String: String] {
        switch self {
        case .phonetic:
            return ["ե": "և", "է": "1", "թ": "2", "փ": "3", "ձ": "4", "ջ": "5",
                    "ր": "6", "չ": "7", "ճ": "8", "ժ": "9", "ծ": "0"]
        case .western:
            return ["«": "1", "»": "2", "ձ": "3", "-": "4", "՛": "5", "՜": "6",
                    "՞": "7", "՚": "8", "օ": "9", "ռ": "0", "ժ": "և"]
        case .hmQwerty:
            return ["ե": "և"]
        case .typewriter:
            return ["՝": "1", "ֆ": "2", "ձ": "3", "֊": "4", "՞": "5", "․": "6",
                    "՛": "7", ")": "8", "օ": "9", "է": "0", "ղ": "և"]
        }
    }
}

enum SecondaryPages {
    private static let sharedRows = [".?!’՟ՙ՚֎‹›", "֊—՞՛՜՝«»"]
    static let numbers = (["1234567890", "-/:;()֏&@\""] + sharedRows).map { $0.map(String.init) }
    static let symbols = (["[]{}#%^*+=", "_\\|~<>•$€₿"] + sharedRows).map { $0.map(String.init) }

    static func heldAlternatives(for character: String) -> [String] {
        character == "֎" ? ["֎", "֍"] : []
    }
}

/// What the owner of the keyboard chose in the app's settings.
public struct KeyboardSettings: Hashable, Sendable {
    public var letterLayout: LetterLayout
    public var commaKey: String
    public var commaAlternatives: [String]
    /// Nil leaves its room to the space bar.
    public var colonKey: String?
    public var colonAlternatives: [String]
    public var showsHints: Bool

    public init(
        letterLayout: LetterLayout, commaKey: String, commaAlternatives: [String],
        colonKey: String?, colonAlternatives: [String], showsHints: Bool
    ) {
        self.showsHints = showsHints
        self.letterLayout = letterLayout
        self.commaKey = commaKey
        self.commaAlternatives = commaAlternatives
        self.colonKey = colonKey
        self.colonAlternatives = colonAlternatives
    }
}
