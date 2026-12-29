public enum LetterLayout: CaseIterable, Sendable {
    case phonetic
    case western
    case hmQwerty
    case typewriter
    /// The letters of iOS Armenian, each where iOS puts it.
    case iosArmenian

    /// Four rows; the last one sits between shift and delete.
    public func letterRows(vyunKey: VyunKey) -> [[String]] {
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
        case .iosArmenian:
            rows = ["էթփձջևրչճժշ", "քոեռտըւիօպխ", "ասդֆգհյկլծ", "զղցվբնմ"]
        }
        return rows.map { row in
            row.map { character in
                let letter = String(character)
                return letter == VyunKey.letter.text ? vyunKey.text : letter
            }
        }
    }

    /// The one character a held letter gives, shown small in the corner of its key.
    func hint(forLetter letter: String) -> String? {
        singleHeldAlternative[letter]
    }

    /// Nil where each row is cut by its own keys.
    var sharedGrid: LetterGrid? {
        switch self {
        case .phonetic, .western, .hmQwerty, .typewriter: return nil
        case .iosArmenian: return LetterGrid(columnCount: 11, flankWidthInColumns: 1.4)
        }
    }

    var padArrangement: PadArrangement {
        switch self {
        case .phonetic, .western, .hmQwerty, .typewriter: return .asOnAPhone
        case .iosArmenian: return .iosArmenian
        }
    }

    func heldAlternatives(forLetter letter: String) -> [String] {
        if let single = hint(forLetter: letter) { return [single] }
        return VyunKey(text: letter)?.heldAlternatives ?? []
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
        case .iosArmenian:
            return ["է": "1", "թ": "2", "փ": "3", "ձ": "4", "ջ": "5",
                    "ր": "6", "չ": "7", "ճ": "8", "ժ": "9", "շ": "0"]
        }
    }
}

/// What the key in the place of «ւ» types, in every letter layout.
public enum VyunKey: CaseIterable, Hashable, Sendable {
    case letter
    case digraph

    init?(text: String) {
        switch text {
        case Self.letter.text: self = .letter
        case Self.digraph.text: self = .digraph
        default: return nil
        }
    }

    var text: String {
        switch self {
        case .letter: return "ւ"
        case .digraph: return "ու"
        }
    }

    var heldAlternatives: [String] {
        let other: VyunKey
        switch self {
        case .letter: other = .digraph
        case .digraph: other = .letter
        }
        return [text, other.text, "եւ", "աւ", "իւ", "ըւ"]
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
    public var vyunKey: VyunKey
    public var commaKey: String
    public var commaAlternatives: [String]
    /// Nil leaves its room to the space bar.
    public var colonKey: String?
    public var colonAlternatives: [String]
    public var showsHints: Bool
    public var showsEmojiKey: Bool

    public init(
        letterLayout: LetterLayout, vyunKey: VyunKey, commaKey: String, commaAlternatives: [String],
        colonKey: String?, colonAlternatives: [String], showsHints: Bool, showsEmojiKey: Bool
    ) {
        self.showsHints = showsHints
        self.showsEmojiKey = showsEmojiKey
        self.letterLayout = letterLayout
        self.vyunKey = vyunKey
        self.commaKey = String(commaKey.prefix(Self.mostCharactersOnAKey))
        self.commaAlternatives = Array(commaAlternatives.prefix(Self.mostAlternatives))
        self.colonKey = colonKey.map { String($0.prefix(Self.mostCharactersOnAKey)) }
        self.colonAlternatives = Array(colonAlternatives.prefix(Self.mostAlternatives))
    }

    /// The person types these texts freely in the app, and every character becomes a picture the keyboard holds.
    static let mostCharactersOnAKey = 4
    static let mostAlternatives = 16
}

/// One grid for every letter row, as on iOS Armenian: a shorter row is centred on it, so its keys sit half a
/// column off the rows around it.
struct LetterGrid: Hashable, Sendable {
    /// The keys of the widest row.
    let columnCount: Double
    /// Of shift and of delete.
    let flankWidthInColumns: Double
}

/// How a letter layout's letters page lies across an iPad.
enum PadArrangement {
    case asOnAPhone
    /// Delete ends the first row and return the third; shift stands at both ends of the fourth, beside the comma and
    /// colon keys; each row starts a quarter key further in than the one above.
    case iosArmenian
}
