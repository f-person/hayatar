/// What the person's own use of emoji adds to the panel: the ones used lately, and the skin tone chosen for each.
public struct EmojiHabits: Hashable, Codable, Sendable {
    /// As written, latest first.
    public private(set) var recent: [String] = []
    /// By an emoji's plain text, the skin tone last chosen for it.
    private var chosenSkinTones: [String: String] = [:]

    public static let recentCapacity = 30

    public init() {}

    /// What a tap on `emoji` writes: the skin tone chosen for it before, else its plain form.
    public func form(of emoji: Emoji) -> String {
        chosenSkinTones[emoji.text].flatMap { emoji.skinTones.contains($0) ? $0 : nil } ?? emoji.text
    }

    /// `form` is `emoji` itself or one of its skin tones.
    public mutating func record(_ form: String, of emoji: Emoji) {
        chosenSkinTones[emoji.text] = form == emoji.text ? nil : form
        recent.removeAll { $0 == form }
        recent.insert(form, at: 0)
        recent.removeLast(max(0, recent.count - Self.recentCapacity))
    }

    /// The skin tones chosen stay.
    public mutating func forgetRecent() {
        recent = []
    }
}
