// Suggestion quality and speed of fastspell against the reference Hunspell on one dictionary.
//   quality <aff> <dic> <compiled> <text file>
// Typing: every prefix of every word of the text; is the intended word among the first six suggestions?
// Corrections: dictionary forms with one and with two letters replaced; is the original among the first six?
#include "../src/dictionary.h"
#include "../src/word_forms.h"
#include "reference.h"
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>

using namespace fastspell;

static double milliseconds() {
    using namespace std::chrono;
    return duration<double, std::milli>(steady_clock::now().time_since_epoch()).count();
}

struct Tally {
    size_t lookups = 0, hits = 0, empty = 0;
    std::vector<double> times;

    void record(const std::vector<std::string> &suggestions, const std::string &intended, double time) {
        lookups++;
        if (suggestions.empty()) empty++;
        size_t shown = std::min<size_t>(6, suggestions.size());
        if (std::find(suggestions.begin(), suggestions.begin() + shown, intended) != suggestions.begin() + shown) hits++;
        times.push_back(time);
    }

    double hitRate() const { return lookups ? 100.0 * hits / lookups : 0; }

    void print(const char *label) {
        if (lookups == 0) { printf("  %-10s no cases\n", label); return; }
        std::sort(times.begin(), times.end());
        double total = 0;
        for (double time : times) total += time;
        printf("  %-10s lookups %5zu  intended in first six %5.1f%%  no suggestions %5.1f%%  mean %8.3f ms  p50 %8.3f  p99 %8.3f  max %8.3f\n", label, lookups,
               100.0 * hits / lookups, 100.0 * empty / lookups, total / lookups, times[lookups / 2], times[lookups * 99 / 100], times.back());
    }
};

// A word as typed, and the word the typist meant.
struct Case {
    std::string typed;
    std::string intended;
};

template <typename Suggest> static double run(const char *label, const std::vector<Case> &cases, Suggest suggest) {
    Tally tally;
    for (const Case &testCase : cases) {
        double start = milliseconds();
        std::vector<std::string> suggestions = suggest(testCase.typed);
        tally.record(suggestions, testCase.intended, milliseconds() - start);
    }
    tally.print(label);
    return tally.hitRate();
}

constexpr size_t suggestionsRequested = 15;
constexpr size_t misspelledEntryCount = 1000;
constexpr CodePoint firstArmenianLowercase = 0x561, lastArmenianLowercase = 0x586;

// Every proper prefix of every word of the text that the dictionary knows. The keyboard looks words up
// in lowercase, so the intended word is lowercase too.
static std::vector<Case> typingCases(const std::string &text, const Dictionary &dictionary) {
    std::vector<Case> cases;
    Text word;
    for (CodePoint c : decodeUtf8(text + " ")) {
        if (isUppercase(c) || isLowercase(c)) {
            word.push_back(lowercased(c));
            continue;
        }
        if (dictionary.spell(encodeUtf8(word))) {
            for (size_t length = 1; length < word.size(); length++) cases.push_back({encodeUtf8(word.substr(0, length)), encodeUtf8(word)});
        }
        word.clear();
    }
    return cases;
}

// Dictionary entries, evenly sampled, with `wrongLetterCount` letters replaced by the next letter of the alphabet.
static std::vector<Case> misspellingCases(const WordList &entries, const Dictionary &dictionary, size_t wrongLetterCount) {
    auto isLowercaseArmenian = [](CodePoint c) { return c >= firstArmenianLowercase && c <= lastArmenianLowercase; };
    std::vector<Case> cases;
    size_t step = entries.size() / misspelledEntryCount + 1;
    for (size_t i = step / 2; i < entries.size(); i += step) {
        Text entry = decodeUtf8(entries[i]);
        if (entry.size() < 4 || entry.size() > 12 || !std::all_of(entry.begin(), entry.end(), isLowercaseArmenian)) continue;
        Text misspelled = entry;
        for (size_t letter = 1; letter <= wrongLetterCount; letter++) {
            CodePoint &c = misspelled[misspelled.size() * letter / (wrongLetterCount + 1)];
            c = c == lastArmenianLowercase ? firstArmenianLowercase : c + 1;
        }
        if (!dictionary.spell(encodeUtf8(misspelled))) cases.push_back({encodeUtf8(misspelled), encodeUtf8(entry)});
    }
    return cases;
}

int main(int argc, char **argv) {
    if (argc < 5) { fprintf(stderr, "usage: quality <aff> <dic> <compiled> <text file>\n"); return 2; }
    ReferenceChecker reference(argv[1], argv[2]);
    std::unique_ptr<Dictionary> dictionary = Dictionary::open(argv[3]);
    if (!dictionary) { fprintf(stderr, "cannot open %s\n", argv[3]); return 1; }
    std::ifstream file(argv[4]);
    std::string text((std::istreambuf_iterator<char>(file)), std::istreambuf_iterator<char>());
    WordForms forms = expandWordForms(DictionarySource::load(argv[1], argv[2]));

    struct { const char *name; std::vector<Case> cases; } sets[] = {
        {"typing the text, every prefix of every known word", typingCases(text, *dictionary)},
        {"one wrong letter", misspellingCases(forms.stems, *dictionary, 1)},
        {"two wrong letters", misspellingCases(forms.stems, *dictionary, 2)}};
    bool isAtLeastAsGood = true;
    for (auto &set : sets) {
        printf("%s:\n", set.name);
        if (set.cases.empty()) { printf("  no cases: is the text file readable?\n"); return 1; }
        double referenceRate = run(ReferenceChecker::name, set.cases, [&](const std::string &typed) { return reference.suggest(typed); });
        double rate = run("fastspell", set.cases, [&](const std::string &typed) { return dictionary->suggest(typed, suggestionsRequested); });
        if (rate < referenceRate) isAtLeastAsGood = false;
    }
    if (!isAtLeastAsGood) printf("FAILED: fastspell offers the intended word less often than the reference\n");
    return isAtLeastAsGood ? 0 : 1;
}
