import Foundation
import HayatarKeyboardCore
import SharedDefaults

/// What the keyboard keeps for as long as its process lives. iOS makes a new view controller every time the
/// keyboard opens and keeps the process, so whatever is costly to read or draw is held here, once.
final class KeyboardResources {
    static let shared = KeyboardResources()

    struct Needs: Equatable {
        var dictionary: SpellCheckDictionary?
        var yevSpelling: YevSpelling
        var wantsNextLetterOdds: Bool
    }

    let artwork = KeyArtwork()
    let loadingQueue = DispatchQueue(label: "dev.fperson.hayatar.loading", qos: .userInitiated)
    private(set) var spellChecker: SpellChecker?
    private(set) var nextLetterOdds: NextLetterOdds?
    private var needsBeingLoaded: Needs?
    private var loadGeneration = 0
    private var waitingForLoad: [() -> Void] = []

    private init() {}

    /// Keeps what `needs` asks for and drops the rest. Whatever has to be read is read off the main thread, and
    /// everyone who asked meanwhile is then told on it. Must be called on the main thread.
    func keep(_ needs: Needs, loaded: @escaping () -> Void) {
        if spellChecker?.dictionaryChoice != needs.dictionary || spellChecker?.yevSpelling != needs.yevSpelling {
            spellChecker = nil
        }
        if !needs.wantsNextLetterOdds {
            nextLetterOdds = nil
        }
        let readsChecker = spellChecker == nil && needs.dictionary != nil
        let readsOdds = nextLetterOdds == nil && needs.wantsNextLetterOdds
        guard readsChecker || readsOdds else {
            needsBeingLoaded = nil
            loadGeneration += 1
            tellThoseWaiting()
            return
        }
        waitingForLoad.append(loaded)
        guard needsBeingLoaded != needs else { return }
        needsBeingLoaded = needs
        loadGeneration += 1
        let generation = loadGeneration
        loadingQueue.async {
            let checker = readsChecker ? needs.dictionary.flatMap { SpellChecker(dictionary: $0, yevSpelling: needs.yevSpelling) } : nil
            assert(checker != nil || !readsChecker, "the chosen dictionary did not open")
            let odds = readsOdds ? Self.readNextLetterOdds() : nil
            DispatchQueue.main.async {
                guard generation == self.loadGeneration else { return }
                self.needsBeingLoaded = nil
                if let checker { self.spellChecker = checker }
                if let odds { self.nextLetterOdds = odds }
                self.tellThoseWaiting()
            }
        }
    }

    private func tellThoseWaiting() {
        let waiting = waitingForLoad
        waitingForLoad = []
        waiting.forEach { $0() }
    }

    private static func readNextLetterOdds() -> NextLetterOdds? {
        Bundle(for: KeyboardResources.self).url(forResource: "hy-letter-triples", withExtension: "tsv")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }.map(NextLetterOdds.init(triplesTable:))
    }
}

extension KeyboardPreferences {
    var resourceNeeds: KeyboardResources.Needs {
        KeyboardResources.Needs(
            dictionary: showsSuggestions || wantsSwipeTyping ? dictionary : nil, yevSpelling: yevSpelling,
            wantsNextLetterOdds: favorsLikelyLetters)
    }
}
