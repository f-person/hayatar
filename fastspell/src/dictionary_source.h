#pragma once
#include "text.h"
#include "unsupported_dictionary.h"
#include <string>
#include <vector>

namespace fastspell {

using Flag = uint32_t;
using FlagSet = std::vector<Flag>;

bool contains(const FlagSet &flags, Flag flag);

struct CharacterClass {
    enum class Kind { anyCharacter, oneOf, noneOf };
    Kind kind = Kind::oneOf;
    Text members;

    bool matches(CodePoint codePoint) const;
};

enum class AffixKind { prefix, suffix };

struct AffixRule {
    AffixKind kind;
    Flag flag;
    bool allowsCrossProduct;
    Text stripped;
    Text appended;
    FlagSet continuation;
    std::vector<CharacterClass> condition;

    bool conditionMatches(const Text &stem) const;
};

struct Entry {
    Text word;
    FlagSet flags;
};

struct Replacement {
    Text pattern;
    Text replacement;
    bool anchorsStart = false;
    bool anchorsEnd = false;
};

// The parsed .aff and .dic pair, limited to the directives this version understands.
struct DictionarySource {
    std::vector<AffixRule> prefixes;
    std::vector<AffixRule> suffixes;
    std::vector<Entry> entries;
    std::vector<Replacement> replacements;
    std::vector<Text> keyboardRows;
    Text ignoredCharacters;
    Flag needAffixFlag = 0;
    Flag forbiddenWordFlag = 0;

    static DictionarySource load(const std::string &affixPath, const std::string &dictionaryPath);
};

}
