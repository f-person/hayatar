#pragma once
#include "swipe.h"
#include "text.h"
#include <array>
#include <memory>
#include <string>
#include <string_view>
#include <vector>

namespace fastspell {

class CompiledDictionary;

// Spell checking and suggestions over a compiled dictionary. Safe to use from several threads at once.
class Dictionary {
public:
    static std::unique_ptr<Dictionary> open(const std::string &path);
    ~Dictionary();

    // Follows Hunspell's rules for capitalisation, trailing dots, numbers and hyphenated words.
    bool spell(std::string_view word) const;
    // Up to `limit` suggestions, best first, in the capitalisation of `word`.
    std::vector<std::string> suggest(std::string_view word, size_t limit) const;
    // How much the text the dictionary was compiled with uses the word: 0 never, then 1 (rare) to 15. A word
    // written with capitals counts as its lowercase form when only that one was used.
    unsigned frequency(std::string_view word) const;
    // The words a finger's path over `keys` may spell, best first; see swipe.h.
    std::vector<std::string> swipe(const std::vector<SwipeKey> &keys, const std::vector<SwipePoint> &path, size_t limit) const;

private:
    explicit Dictionary(std::unique_ptr<CompiledDictionary> compiled);

    enum class PlainWordVerdict { accepted, rejected, needsFullCheck };

    std::unique_ptr<CompiledDictionary> compiled;

    // For code points below the bound: the symbol (0 if none), or one of the two markers.
    static constexpr CodePoint directLookupBound = 0x600;
    static constexpr uint8_t ignoredMarker = 0xFF;
    std::array<uint8_t, directLookupBound> directSymbols{};
    std::array<bool, directLookupBound> needsFullCheck{};

    PlainWordVerdict spellPlainWord(std::string_view word) const;
    bool spellText(const Text &word, std::vector<Text> &wordsBeingChecked) const;
    bool spellCleaned(const Text &word, bool isAbbreviation, std::vector<Text> &wordsBeingChecked) const;
};

}
