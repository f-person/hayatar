#include "word_forms.h"
#include <algorithm>
#include <cstring>
#include <unordered_map>
#include <unordered_set>

namespace fastspell {

namespace {

bool startsWith(const Text &text, const Text &prefix) {
    return text.size() >= prefix.size() && text.compare(0, prefix.size(), prefix) == 0;
}

bool endsWith(const Text &text, const Text &suffix) {
    return text.size() >= suffix.size() && text.compare(text.size() - suffix.size(), suffix.size(), suffix) == 0;
}

class Expander {
public:
    explicit Expander(const DictionarySource &source) : source(source) {
        for (size_t i = 0; i < source.suffixes.size(); i++) suffixesByFlag[source.suffixes[i].flag].push_back(i);
    }

    WordForms run() {
        std::unordered_set<Text> seenWords, forbiddenWords;
        for (const Entry &entry : source.entries) {
            bool isFirstHomonym = seenWords.insert(entry.word).second;
            if (isFirstHomonym && isForbidden(entry)) forbiddenWords.insert(entry.word);
        }
        auto addUnlessForbidden = [&](WordList &list) {
            return [&](const Text &form) { if (!forbiddenWords.count(form)) list.add(form); };
        };

        WordForms result;
        for (const Entry &entry : source.entries) {
            if (isForbidden(entry)) continue;
            if (!needsAffix(entry)) addUnlessForbidden(result.stems)(entry.word);
            expandWithStem(entry, addUnlessForbidden(result.accepted));
        }
        result.accepted.sortAndDeduplicate();
        result.stems.sortAndDeduplicate();

        for (const Text &word : forbiddenWords) result.forbidden.add(word);
        for (const Entry &entry : source.entries) {
            if (isForbidden(entry)) expand(entry, [&](const Text &form) { result.forbidden.add(form); });
        }
        result.forbidden.sortAndDeduplicate();
        for (size_t i = 0; i < result.forbidden.size(); i++) {
            // Hunspell rejects or accepts such a form depending on which derivation it finds first.
            if (result.accepted.contains(result.forbidden[i])) {
                throw UnsupportedDictionary("a word form derives from both a forbidden and an allowed entry: " + std::string(result.forbidden[i]));
            }
        }

        for (const Entry &entry : source.entries) {
            Capitalisation capitalisation = capitalisationOf(entry.word);
            bool hasCapitalisedTwin = capitalisation == Capitalisation::mixed || (capitalisation == Capitalisation::all && !entry.flags.empty());
            if (!hasCapitalisedTwin || isForbidden(entry)) continue;
            Entry twin = entry;
            twin.word = withCapitalAt(allLowercase(twin.word), 0);
            // The runtime looks twins up only for words with a capital letter.
            if (!isUppercase(twin.word[0])) throw UnsupportedDictionary("a mixed-case entry that starts without a letter: " + encodeUtf8(entry.word));
            if (!seenWords.count(twin.word)) expandWithStem(twin, addUnlessForbidden(result.acceptedInAllCapitalsOnly));
        }
        result.acceptedInAllCapitalsOnly.sortAndDeduplicate();
        return result;
    }

private:
    const DictionarySource &source;
    std::unordered_map<Flag, std::vector<size_t>> suffixesByFlag;

    bool isForbidden(const Entry &entry) const { return contains(entry.flags, source.forbiddenWordFlag); }
    bool needsAffix(const Entry &entry) const { return contains(entry.flags, source.needAffixFlag); }
    bool needsAffix(const AffixRule &rule) const { return contains(rule.continuation, source.needAffixFlag); }

    template <typename Emit> void expandWithStem(const Entry &entry, Emit emit) const {
        if (!needsAffix(entry)) emit(entry.word);
        expand(entry, emit);
    }

    // Hunspell compares the stem's byte length with the condition's character count.
    static bool isLongEnoughForCondition(const Text &stem, const AffixRule &rule) {
        return encodeUtf8(stem).size() >= rule.condition.size();
    }

    static bool applySuffix(const Text &stem, const AffixRule &suffix, Text &result) {
        if (!endsWith(stem, suffix.stripped) || stem.size() == suffix.stripped.size()) return false;
        if (!isLongEnoughForCondition(stem, suffix) || !suffix.conditionMatches(stem)) return false;
        result.assign(stem, 0, stem.size() - suffix.stripped.size());
        result += suffix.appended;
        return true;
    }

    static bool applyPrefix(const Text &stem, const AffixRule &prefix, Text &result) {
        if (!startsWith(stem, prefix.stripped) || stem.size() == prefix.stripped.size()) return false;
        if (!prefix.conditionMatches(stem)) return false;
        result = prefix.appended;
        result.append(stem, prefix.stripped.size(), Text::npos);
        return true;
    }

    template <typename Visit> void forEachSuffixWithFlagIn(const FlagSet &flags, Visit visit) const {
        for (Flag flag : flags) {
            auto found = suffixesByFlag.find(flag);
            if (found == suffixesByFlag.end()) continue;
            for (size_t index : found->second) visit(source.suffixes[index]);
        }
    }

    template <typename Emit> void expand(const Entry &entry, Emit emit) const {
        const Text &stem = entry.word;
        Text withSuffix, withTwoSuffixes, prefixed;

        for (const AffixRule &prefix : source.prefixes) {
            if (contains(entry.flags, prefix.flag) && !needsAffix(prefix) && applyPrefix(stem, prefix, prefixed)) emit(prefixed);
        }

        forEachSuffixWithFlagIn(entry.flags, [&](const AffixRule &suffix) {
            if (!applySuffix(stem, suffix, withSuffix)) return;
            if (!needsAffix(suffix)) emit(withSuffix);
            forEachSuffixWithFlagIn(suffix.continuation, [&](const AffixRule &outer) {
                if (applySuffix(withSuffix, outer, withTwoSuffixes)) emit(withTwoSuffixes);
            });
        });

        for (const AffixRule &prefix : source.prefixes) {
            if (!prefix.allowsCrossProduct) continue;
            bool stemHasPrefixFlag = contains(entry.flags, prefix.flag);
            auto withInnerSuffix = [&](const AffixRule &suffix) {
                if (!suffix.allowsCrossProduct || !applySuffix(stem, suffix, withSuffix)) return;
                bool prefixIsLicensed = stemHasPrefixFlag || contains(suffix.continuation, prefix.flag);
                if (prefixIsLicensed && (!needsAffix(suffix) || !needsAffix(prefix)) && applyPrefix(withSuffix, prefix, prefixed)) emit(prefixed);
                forEachSuffixWithFlagIn(suffix.continuation, [&](const AffixRule &outer) {
                    if (!outer.allowsCrossProduct || !applySuffix(withSuffix, outer, withTwoSuffixes)) return;
                    bool innerIsValid = contains(outer.continuation, prefix.flag) ? contains(entry.flags, suffix.flag) : prefixIsLicensed;
                    if (innerIsValid && isLongEnoughForCondition(withTwoSuffixes, prefix) && applyPrefix(withTwoSuffixes, prefix, prefixed)) emit(prefixed);
                });
            };
            forEachSuffixWithFlagIn(entry.flags, withInnerSuffix);
            forEachSuffixWithFlagIn(prefix.continuation, [&](const AffixRule &suffix) {
                if (!contains(entry.flags, suffix.flag)) withInnerSuffix(suffix);
            });
        }
    }
};

}

void WordList::add(const Text &word) {
    starts.push_back(bytes.size());
    for (CodePoint c : word) appendUtf8(bytes, c);
    bytes.push_back('\0');
}

void WordList::addAll(const WordList &other) {
    uint64_t shift = bytes.size();
    bytes += other.bytes;
    for (uint64_t start : other.starts) starts.push_back(start + shift);
}

void WordList::sortAndDeduplicate() {
    const char *base = bytes.data();
    std::sort(starts.begin(), starts.end(), [base](uint64_t a, uint64_t b) { return strcmp(base + a, base + b) < 0; });
    starts.erase(std::unique(starts.begin(), starts.end(), [base](uint64_t a, uint64_t b) { return strcmp(base + a, base + b) == 0; }), starts.end());
}

bool WordList::contains(std::string_view word) const {
    const char *base = bytes.data();
    auto found = std::lower_bound(starts.begin(), starts.end(), word, [base](uint64_t start, std::string_view value) { return std::string_view(base + start) < value; });
    return found != starts.end() && std::string_view(base + *found) == word;
}

WordForms expandWordForms(const DictionarySource &source) {
    return Expander(source).run();
}

}
