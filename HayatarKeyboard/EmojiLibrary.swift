import CoreText
import HayatarKeyboardCore
import UIKit

/// The emoji this device can draw and the search over them. Read from the bundle when the panel is first opened.
struct EmojiLibrary {
    let catalog: EmojiCatalog
    let search: EmojiSearch

    /// Takes tens of milliseconds: call off the main thread.
    init?(bundle: Bundle) {
        guard let url = bundle.url(forResource: "emoji-hy", withExtension: "tsv"),
              let table = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let shipped = EmojiCatalog(table: table)
        guard let newestDrawn = shipped.newestOfEachVersion.first(where: { Self.fontDraws($0.text) }) else { return nil }
        catalog = shipped.limited(to: newestDrawn.version)
        search = EmojiSearch(catalog)
    }

    func sections(_ habits: EmojiHabits) -> [EmojiPanelSection.Content] {
        EmojiPanelSection.all.map { section in
            switch section {
            case .recent: return (section, recentItems(habits))
            case .category(let category): return (section, items(catalog.emoji(in: category), habits))
            }
        }
    }

    /// What the search shows for `query`: the emoji used lately while nothing is typed.
    func found(_ query: String, _ habits: EmojiHabits) -> [EmojiPanelItem] {
        query.isEmpty ? recentItems(habits) : items(search.emoji(matching: query).prefix(Self.mostFound), habits)
    }

    private static let mostFound = 100

    private func items<Found: Sequence>(_ emoji: Found, _ habits: EmojiHabits) -> [EmojiPanelItem] where Found.Element == Emoji {
        emoji.map { EmojiPanelItem(emoji: $0, form: habits.form(of: $0)) }
    }

    private func recentItems(_ habits: EmojiHabits) -> [EmojiPanelItem] {
        habits.recent.compactMap { form in catalog.emoji(writtenAs: form).map { EmojiPanelItem(emoji: $0, form: form) } }
    }

    /// An emoji the system's font lacks comes out as several glyphs or in a stand-in font.
    private static func fontDraws(_ emoji: String) -> Bool {
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: emoji, attributes: [.font: UIFont.systemFont(ofSize: 20)]))
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun], runs.count == 1, CTRunGetGlyphCount(runs[0]) == 1,
              let font = (CTRunGetAttributes(runs[0]) as NSDictionary)[kCTFontAttributeName as String] else { return false }
        return (CTFontCopyPostScriptName(font as! CTFont) as String).contains("AppleColorEmoji")
    }
}

/// An emoji as the panel shows and writes it: in the skin tone chosen for it before, or as it was written lately.
struct EmojiPanelItem: Hashable {
    let emoji: Emoji
    let form: String
}

enum EmojiPanelSection: Hashable {
    case recent
    case category(EmojiCategory)

    typealias Content = (section: EmojiPanelSection, items: [EmojiPanelItem])

    static let all: [EmojiPanelSection] = [.recent] + EmojiCategory.allCases.map(EmojiPanelSection.category)

    var title: String {
        switch self {
        case .recent: return "ՀԱՃԱԽ ԳՈՐԾԱԾՎԱԾ"
        case .category(.smileysAndPeople): return "ԺՊԻՏԻԿՆԵՐ Եւ ԱՆՁԻՆՔ"
        case .category(.animalsAndNature): return "ԿԵՆԴԱՆԻՆԵՐ Եւ ԲՆՈՒԹՅՈՒՆ"
        case .category(.foodAndDrink): return "ՍՆՈՒՆԴ Եւ ԸՄՊԵԼԻՔ"
        case .category(.activity): return "ԶԲԱՂՄՈՒՆՔ"
        case .category(.travelAndPlaces): return "ՃԱՄՓՈՐԴՈՒԹՅՈՒՆ Եւ ՎԱՅՐԵՐ"
        case .category(.objects): return "ԻՐԵՐ"
        case .category(.symbols): return "ՆՇԱՆՆԵՐ"
        case .category(.flags): return "ԴՐՈՇՆԵՐ"
        }
    }

    /// SF Symbols that exist on iOS 15.
    var symbolName: String {
        switch self {
        case .recent: return "clock"
        case .category(.smileysAndPeople): return "face.smiling"
        case .category(.animalsAndNature): return "pawprint"
        case .category(.foodAndDrink): return "fork.knife"
        case .category(.activity): return "sportscourt"
        case .category(.travelAndPlaces): return "car"
        case .category(.objects): return "lightbulb"
        case .category(.symbols): return "music.note"
        case .category(.flags): return "flag"
        }
    }
}

extension EmojiHabits {
    private static let storageKey = "emojiHabits"

    /// Kept by the keyboard alone, on this device.
    static func stored() -> EmojiHabits {
        UserDefaults.standard.data(forKey: storageKey).flatMap { try? JSONDecoder().decode(EmojiHabits.self, from: $0) } ?? EmojiHabits()
    }

    func store() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.storageKey)
    }
}
