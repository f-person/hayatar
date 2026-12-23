#include "dictionary.h"
#include "compiled_dictionary.h"
#include "suggester.h"
#include <algorithm>

namespace fastspell {

namespace {

// Hunspell's limits on one word.
constexpr size_t maximumWordBytes = 300;
constexpr size_t maximumBreakDepth = 10;

// Hunspell accepts digit groups joined by single separators, such as 1,234.5 or 10-20.
bool isNumber(const Text &word) {
    bool lastWasDigit = false;
    for (CodePoint c : word) {
        if (c >= '0' && c <= '9') {
            lastWasDigit = true;
        } else if (c == ',' || c == '.' || c == '-') {
            if (!lastWasDigit) return false;
            lastWasDigit = false;
        } else {
            return false;
        }
    }
    return lastWasDigit;
}

}

std::unique_ptr<Dictionary> Dictionary::open(const std::string &path) {
    std::unique_ptr<CompiledDictionary> compiled = CompiledDictionary::open(path);
    if (!compiled) return nullptr;
    return std::unique_ptr<Dictionary>(new Dictionary(std::move(compiled)));
}

Dictionary::Dictionary(std::unique_ptr<CompiledDictionary> opened) : compiled(std::move(opened)) {
    static_assert(maximumAlphabetSize < ignoredMarker, "a symbol must not collide with the ignored marker");
    for (CodePoint c = 0; c < directLookupBound; c++) {
        directSymbols[c] = compiled->isIgnored(c) ? ignoredMarker : compiled->symbolOf(c);
        needsFullCheck[c] = isUppercase(c) || c == '-' || c == '.' || c == ' ' || (c >= '0' && c <= '9');
    }
}

Dictionary::~Dictionary() = default;

// The common case, without allocation: a lowercase word without digits, dots or hyphens is in the dictionary or it is not.
Dictionary::PlainWordVerdict Dictionary::spellPlainWord(std::string_view word) const {
    uint32_t node = compiled->acceptedRoot();
    bool endsWord = false, hasCharacters = false, isMissing = false;
    const unsigned char *bytes = reinterpret_cast<const unsigned char *>(word.data());
    size_t size = word.size();
    for (size_t i = 0; i < size;) {
        CodePoint c = bytes[i];
        if (c < 0x80) {
            i += 1;
        } else if (c >= 0xC0 && c < 0xE0 && i + 1 < size) {
            c = ((c & 0x1F) << 6) | (bytes[i + 1] & 0x3F);
            i += 2;
        } else {
            return PlainWordVerdict::needsFullCheck;
        }
        if (c >= directLookupBound || needsFullCheck[c]) return PlainWordVerdict::needsFullCheck;
        uint8_t symbol = directSymbols[c];
        if (symbol == ignoredMarker) continue;
        hasCharacters = true;
        if (isMissing) continue;
        const Edge *edge = symbol == 0 ? nullptr : compiled->edgeFor(node, symbol);
        if (!edge) {
            isMissing = true;
            continue;
        }
        endsWord = edge->endsWord();
        node = edge->target();
    }
    if (!hasCharacters) return PlainWordVerdict::needsFullCheck;
    return !isMissing && endsWord ? PlainWordVerdict::accepted : PlainWordVerdict::rejected;
}

bool Dictionary::spell(std::string_view word) const {
    PlainWordVerdict verdict = spellPlainWord(word);
    if (verdict != PlainWordVerdict::needsFullCheck) return verdict == PlainWordVerdict::accepted;
    if (word.size() >= maximumWordBytes) return false;
    std::vector<Text> wordsBeingChecked;
    return spellText(decodeUtf8(word), wordsBeingChecked);
}

bool Dictionary::spellText(const Text &input, std::vector<Text> &wordsBeingChecked) const {
    if (std::find(wordsBeingChecked.begin(), wordsBeingChecked.end(), input) != wordsBeingChecked.end()) return false;
    if (wordsBeingChecked.size() >= maximumBreakDepth) return false;
    if (encodeUtf8(input).size() >= maximumWordBytes) return false;

    CleanedWord cleaned = compiled->cleanedForLookup(input);
    if (cleaned.word.empty()) return true;
    wordsBeingChecked.push_back(input);
    bool isAccepted = spellCleaned(cleaned.word, cleaned.hadTrailingDots, wordsBeingChecked);
    wordsBeingChecked.pop_back();
    return isAccepted;
}

bool Dictionary::spellCleaned(const Text &word, bool isAbbreviation, std::vector<Text> &wordsBeingChecked) const {
    if (isNumber(word)) return true;
    Capitalisation capitalisation = capitalisationOf(word);
    // The capitalised twins of mixed-case entries are visible to every word except one with a single initial capital.
    bool seesTwins = capitalisation != Capitalisation::initial;
    bool metForbidden = false;
    auto hasForm = [&](const Text &candidate) {
        if (compiled->contains(compiled->forbiddenRoot(), candidate)) metForbidden = true;
        return compiled->contains(compiled->acceptedRoot(), candidate)
            || (seesTwins && compiled->contains(compiled->acceptedInAllCapitalsOnlyRoot(), candidate));
    };

    Text wordToBreak = word;
    bool isAccepted = false;
    if (capitalisation == Capitalisation::none || capitalisation == Capitalisation::mixed) {
        isAccepted = hasForm(word) || (isAbbreviation && hasForm(word + U'.'));
        if (!isAccepted && capitalisation == Capitalisation::mixed && isUppercase(word[0])) {
            Text startingLowercase = word;
            startingLowercase[0] = lowercased(startingLowercase[0]);
            isAccepted = hasForm(startingLowercase);
        }
    } else {
        Text lower = allLowercase(word);
        Text capitalised = withCapitalAt(lower, 0);
        if (capitalisation == Capitalisation::all) {
            wordToBreak = capitalised;
            isAccepted = hasForm(word) || (isAbbreviation && hasForm(word + U'.'));
            size_t apostrophe = lower.find(U'\'');
            if (!isAccepted && apostrophe != Text::npos && apostrophe + 1 < lower.size()) {
                Text afterApostrophe = withCapitalAt(lower, apostrophe + 1);
                isAccepted = hasForm(afterApostrophe) || hasForm(withCapitalAt(afterApostrophe, 0));
            }
        }
        if (!isAccepted) isAccepted = hasForm(capitalised);
        if (!isAccepted && !metForbidden) {
            isAccepted = hasForm(lower) || (isAbbreviation && (hasForm(lower + U'.') || hasForm(capitalised + U'.')));
        }
    }
    if (isAccepted) return true;
    if (metForbidden) return false;

    // Hunspell's default BREAK table: a hyphen at either end is dropped, and a word splits at an inner hyphen.
    if (size_t(std::count(wordToBreak.begin(), wordToBreak.end(), U'-')) >= maximumBreakDepth) return false;
    if (wordToBreak.size() > 1 && wordToBreak.front() == '-' && spellText(wordToBreak.substr(1), wordsBeingChecked)) return true;
    if (wordToBreak.size() > 1 && wordToBreak.back() == '-' && spellText(wordToBreak.substr(0, wordToBreak.size() - 1), wordsBeingChecked)) return true;
    auto splitsAt = [&](size_t hyphen) {
        return spellText(wordToBreak.substr(hyphen + 1), wordsBeingChecked) && spellText(wordToBreak.substr(0, hyphen), wordsBeingChecked);
    };
    auto isInner = [&](size_t hyphen) { return hyphen != Text::npos && hyphen > 0 && hyphen + 1 < wordToBreak.size(); };
    size_t firstHyphen = wordToBreak.find(U'-');
    if (!isInner(firstHyphen)) return false;
    size_t secondHyphen = wordToBreak.find(U'-', firstHyphen + 1);
    return (isInner(secondHyphen) && splitsAt(secondHyphen)) || splitsAt(firstHyphen);
}

std::vector<std::string> Dictionary::suggest(std::string_view word, size_t limit) const {
    return suggestWords(*compiled, word, limit);
}

std::vector<std::string> Dictionary::swipe(const std::vector<SwipeKey> &keys, const std::vector<SwipePoint> &path, size_t limit) const {
    return readSwipe(*compiled, keys, path, limit);
}

unsigned Dictionary::frequency(std::string_view word) const {
    Text cleaned = compiled->cleanedForLookup(decodeUtf8(word)).word;
    unsigned level = compiled->frequencyLevel(cleaned);
    return level != 0 ? level : compiled->frequencyLevel(allLowercase(cleaned));
}

}
