public enum EmojiCategory: String, CaseIterable, Hashable, Sendable {
    case smileysAndPeople
    case animalsAndNature
    case foodAndDrink
    case activity
    case travelAndPlaces
    case objects
    case symbols
    case flags
}

/// The Unicode Emoji version that added an emoji, such as 15.1.
public struct EmojiVersion: Hashable, Comparable, Sendable {
    public let major: Int
    public let minor: Int

    public init?(_ text: Substring) {
        let parts = text.split(separator: ".")
        guard parts.count == 2, let major = Int(parts[0]), let minor = Int(parts[1]) else { return nil }
        self.major = major
        self.minor = minor
    }

    public static func < (left: EmojiVersion, right: EmojiVersion) -> Bool {
        (left.major, left.minor) < (right.major, right.minor)
    }
}

public struct Emoji: Hashable, Sendable {
    /// What it writes; this is also what tells one emoji from another wherever one is stored.
    public let text: String
    public let version: EmojiVersion
    public let category: EmojiCategory
    /// The same emoji in each skin tone, light to dark; empty when it has none.
    public let skinTones: [String]
    public let name: String
    public let keywords: [String]
}

/// The emoji the panel offers, in the order it shows them.
public struct EmojiCatalog: Sendable {
    public let emoji: [Emoji]

    /// `table` has a row per emoji: text, version, category, skin tones (spaces between), name and keywords
    /// (| between), with tabs between the fields.
    public init(table: String) {
        emoji = table.split(separator: "\n").compactMap { row in
            let fields = row.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 6, let version = EmojiVersion(fields[1]),
                  let category = EmojiCategory(rawValue: String(fields[2])) else { return nil }
            return Emoji(
                text: String(fields[0]), version: version, category: category,
                skinTones: fields[3].split(separator: " ").map(String.init), name: String(fields[4]),
                keywords: fields[5].split(separator: "|").map(String.init))
        }
    }

    private init(emoji: [Emoji]) {
        self.emoji = emoji
    }

    /// One emoji of each version, newest version first: the newest that the device's font draws tells which
    /// versions it has.
    public var newestOfEachVersion: [Emoji] {
        var seen: Set<EmojiVersion> = []
        return emoji.filter { seen.insert($0.version).inserted }.sorted { $0.version > $1.version }
    }

    public func limited(to newestVersion: EmojiVersion) -> EmojiCatalog {
        EmojiCatalog(emoji: emoji.filter { $0.version <= newestVersion })
    }

    /// The emoji that `form` is, plain or in a skin tone.
    public func emoji(writtenAs form: String) -> Emoji? {
        emoji.first { $0.text == form || $0.skinTones.contains(form) }
    }

    public func emoji(in category: EmojiCategory) -> [Emoji] {
        emoji.filter { $0.category == category }
    }
}
