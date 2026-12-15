// Compares fastspell with a reference Hunspell, word by word: upstream by default, or the copy the app
// ships when built with -DREFERENCE_IS_SHIPPED_COPY.
//   differential <aff> <dic> <compiled> [check every Nth affix candidate, default 1]
//
// Three groups of words are compared:
// 1. the dictionary's own word forms, which the reference must accept;
// 2. affix candidates: every entry with every affix rule attached without regard to flags or conditions;
// 3. variants of word forms: other capitalisations, dots, hyphens, apostrophes and single-character edits.
//
// The shipped copy has no Unicode case table and older hyphen rules, so against it disagreements are
// counted by cause and only unexplained ones fail the test.
#include "../src/dictionary.h"
#include "../src/word_forms.h"
#include "reference.h"
#include <algorithm>
#include <array>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

using namespace fastspell;

namespace {

// Both Hunspell versions refuse longer words; the shipped copy's limit is the lower one.
constexpr size_t maximumComparedBytes = 90;
constexpr size_t maximumFormsChecked = 2000000;
constexpr size_t variantSourceForms = 150000;
constexpr size_t examplesPrintedPerCause = 12;

enum class Cause { capitalLetter, hyphen, noLetters, unexplained };
constexpr std::array<const char *, 4> causeNames = {"has a capital letter", "has a hyphen", "has no letters", "unexplained"};

class Comparison {
public:
    Comparison(ReferenceChecker &reference, const Dictionary &dictionary) : reference(reference), dictionary(dictionary) {}

    size_t comparedCount = 0;
    size_t acceptedByReferenceCount = 0;
    std::array<size_t, 4> disagreementsByCause{};

    size_t disagreementCount() const {
        size_t total = 0;
        for (size_t count : disagreementsByCause) total += count;
        return total;
    }
    size_t count(Cause cause) const { return disagreementsByCause[size_t(cause)]; }

    void check(const Text &word, const char *group) {
        std::string encoded = encodeUtf8(word);
        if (encoded.empty() || encoded.size() > maximumComparedBytes) return;
        bool expected = reference.spell(encoded);
        bool actual = dictionary.spell(encoded);
        comparedCount++;
        if (expected) acceptedByReferenceCount++;
        if (expected == actual) return;
        Cause cause = causeOf(word, actual);
        if (disagreementsByCause[size_t(cause)]++ < examplesPrintedPerCause) {
            printf("  DISAGREE [%s, %s] %s: reference=%d fastspell=%d\n", group, causeNames[size_t(cause)], encoded.c_str(), expected, actual);
        }
    }

private:
    ReferenceChecker &reference;
    const Dictionary &dictionary;

    static Cause causeOf(const Text &word, bool isAcceptedByFastspell) {
        auto isLetterOrDigit = [](CodePoint c) { return isUppercase(c) || isLowercase(c) || (c >= '0' && c <= '9'); };
        if (isAcceptedByFastspell && std::none_of(word.begin(), word.end(), isLetterOrDigit)) return Cause::noLetters;
        if (std::any_of(word.begin(), word.end(), isUppercase)) return Cause::capitalLetter;
        if (word.find(U'-') != Text::npos) return Cause::hyphen;
        return Cause::unexplained;
    }
};

// A fixed-seed generator, so every run compares the same words.
uint64_t nextRandom() {
    static uint64_t state = 88172645463325252ull;
    state ^= state << 13;
    state ^= state >> 7;
    state ^= state << 17;
    return state;
}

size_t countFormsRejectedByReference(ReferenceChecker &reference, const WordList &forms) {
    size_t step = forms.size() / maximumFormsChecked + 1;
    size_t rejectedCount = 0;
    for (size_t i = 0; i < forms.size(); i += step) {
        std::string form(forms[i]);
        if (form.size() > maximumComparedBytes) continue;
        if (!reference.spell(form) && rejectedCount++ < examplesPrintedPerCause) printf("  FORM REJECTED BY THE REFERENCE: %s\n", form.c_str());
    }
    return rejectedCount;
}

Text withAffixAttached(const Text &word, const AffixRule &rule) {
    if (rule.kind == AffixKind::prefix) return rule.appended + word;
    bool canStrip = word.size() > rule.stripped.size();
    return (canStrip ? word.substr(0, word.size() - rule.stripped.size()) : word) + rule.appended;
}

void compareAffixCandidates(Comparison &comparison, const DictionarySource &source, size_t sampling) {
    size_t candidateIndex = 0;
    for (const Entry &entry : source.entries) {
        comparison.check(entry.word, "entry");
        for (const AffixRule &prefix : source.prefixes) comparison.check(withAffixAttached(entry.word, prefix), "prefix");
        for (const AffixRule &suffix : source.suffixes) {
            if (candidateIndex++ % sampling != 0) continue;
            Text withSuffix = withAffixAttached(entry.word, suffix);
            comparison.check(withSuffix, "suffix");
            if (nextRandom() % 8 == 0) {
                for (const AffixRule &prefix : source.prefixes) comparison.check(withAffixAttached(withSuffix, prefix), "prefix and suffix");
            }
            if (nextRandom() % 16 == 0) {
                Text withTwoSuffixes = withAffixAttached(withSuffix, source.suffixes[nextRandom() % source.suffixes.size()]);
                comparison.check(withTwoSuffixes, "two suffixes");
                for (const AffixRule &prefix : source.prefixes) comparison.check(withAffixAttached(withTwoSuffixes, prefix), "prefix and two suffixes");
            }
        }
    }
}

Text withOneRandomEdit(Text word, const Text &alphabet) {
    size_t position = nextRandom() % word.size();
    CodePoint letter = alphabet[nextRandom() % alphabet.size()];
    switch (nextRandom() % 4) {
    case 0: word[position] = letter; break;
    case 1: word.erase(position, 1); break;
    case 2: word.insert(position, 1, letter); break;
    default: if (position + 1 < word.size()) std::swap(word[position], word[position + 1]);
    }
    return word;
}

void compareVariants(Comparison &comparison, const WordList &forms, const DictionarySource &source) {
    Text alphabet;
    for (const Entry &entry : source.entries) {
        for (CodePoint c : entry.word) if (alphabet.find(c) == Text::npos) alphabet.push_back(c);
    }
    size_t step = forms.size() / variantSourceForms + 1;
    for (size_t i = 0; i < forms.size(); i += step) {
        Text form = decodeUtf8(forms[i]);
        Text other = decodeUtf8(forms[nextRandom() % forms.size()]);
        Text upper = form;
        for (CodePoint &c : upper) c = uppercased(c);
        Text capitalised = withCapitalAt(form, 0);
        Text edited = withOneRandomEdit(form, alphabet);
        for (const Text &variant : {upper, capitalised, allLowercase(form), edited, withCapitalAt(form, form.size() / 2), form + U".", upper + U"..",
                                    form + U"-" + other, upper + U"-" + other, U"-" + form, form + U"-", form + U"--" + other, edited + U"-" + other,
                                    capitalised + U"-" + capitalised, form + U"՞", U"12" + form, form + U"'" + other, upper + U"'" + upper}) {
            comparison.check(variant, "variant");
        }
    }
    for (const char32_t *word : {U" ", U".", U"...", U"123", U"1,5", U"1-2", U"-1", U"1-", U"12a", U"1.", U"-", U"--", U"a-", U"։", U"ա", U"Ա"}) {
        comparison.check(word, "fixed");
    }
}

}

int main(int argc, char **argv) {
    if (argc < 4) { fprintf(stderr, "usage: differential <aff> <dic> <compiled> [sampling]\n"); return 2; }
    size_t sampling = std::max<size_t>(1, argc > 4 ? strtoul(argv[4], NULL, 10) : 1);
    ReferenceChecker reference(argv[1], argv[2]);
    std::unique_ptr<Dictionary> dictionary = Dictionary::open(argv[3]);
    if (!dictionary) { fprintf(stderr, "cannot open %s\n", argv[3]); return 1; }
    DictionarySource source = DictionarySource::load(argv[1], argv[2]);
    WordForms forms = expandWordForms(source);

    size_t rejectedFormCount = countFormsRejectedByReference(reference, forms.accepted);
    printf("word forms: %zu, rejected by the reference: %zu\n", forms.accepted.size(), rejectedFormCount);

    Comparison comparison(reference, *dictionary);
    compareAffixCandidates(comparison, source, sampling);
    printf("affix candidates: compared %zu, accepted by the reference %zu, disagreements %zu\n", comparison.comparedCount,
           comparison.acceptedByReferenceCount, comparison.disagreementCount());
    size_t comparedBefore = comparison.comparedCount;
    compareVariants(comparison, forms.accepted, source);
    printf("variants: compared %zu\n", comparison.comparedCount - comparedBefore);
    printf("TOTAL disagreements: %zu (with a capital letter %zu, with a hyphen %zu, without letters %zu, unexplained %zu), forms rejected: %zu\n",
           comparison.disagreementCount(), comparison.count(Cause::capitalLetter), comparison.count(Cause::hyphen), comparison.count(Cause::noLetters),
           comparison.count(Cause::unexplained), rejectedFormCount);
#ifdef REFERENCE_IS_SHIPPED_COPY
    return comparison.count(Cause::unexplained) == 0 ? 0 : 1;
#else
    return comparison.disagreementCount() == 0 && rejectedFormCount == 0 ? 0 : 1;
#endif
}
