// Speed and memory of fastspell against the reference Hunspell on one dictionary.
//   benchmark <aff> <dic> <compiled> <text file>
#include "../src/dictionary.h"
#include "../src/word_forms.h"
#include "reference.h"
#include <chrono>
#include <cstdio>
#include <fstream>
#include <iterator>
#include <mach/mach.h>
#include <string>
#include <vector>

using namespace fastspell;

static double milliseconds() {
    using namespace std::chrono;
    return duration<double, std::milli>(steady_clock::now().time_since_epoch()).count();
}

static double footprintMegabytes() {
    task_vm_info_data_t info;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count);
    return info.phys_footprint / 1048576.0;
}

template <typename Check> static void measureSpelling(const char *label, const std::vector<std::string> &words, Check check) {
    size_t accepted = 0;
    int rounds = 0;
    double start = milliseconds(), elapsed = 0;
    do {
        for (const std::string &word : words) accepted += check(word) ? 1 : 0;
        rounds++;
        elapsed = milliseconds() - start;
    } while (elapsed < 400);
    double nanoseconds = elapsed * 1e6 / (double(words.size()) * rounds);
    printf("  %-22s %8.0f ns per word   %6.2f million words per second   accepted %zu of %zu\n", label, nanoseconds, 1000 / nanoseconds, accepted / rounds, words.size());
}

int main(int argc, char **argv) {
    if (argc < 5) { fprintf(stderr, "usage: benchmark <aff> <dic> <compiled> <text file>\n"); return 2; }

    double before = footprintMegabytes();
    double start = milliseconds();
    std::unique_ptr<Dictionary> dictionary = Dictionary::open(argv[3]);
    double fastLoad = milliseconds() - start;
    if (!dictionary) { fprintf(stderr, "cannot open %s\n", argv[3]); return 1; }
    dictionary->spell("ա");
    double fastFootprint = footprintMegabytes() - before;

    before = footprintMegabytes();
    start = milliseconds();
    ReferenceChecker reference(argv[1], argv[2]);
    double referenceLoad = milliseconds() - start;
    double referenceFootprint = footprintMegabytes() - before;

    printf("load:      %s %8.2f ms   fastspell %8.3f ms\n", ReferenceChecker::name, referenceLoad, fastLoad);
    printf("footprint: %s %8.2f MB   fastspell %8.3f MB\n", ReferenceChecker::name, referenceFootprint, fastFootprint);

    std::ifstream file(argv[4]);
    std::string text((std::istreambuf_iterator<char>(file)), std::istreambuf_iterator<char>());
    std::vector<std::string> textWords;
    std::string current;
    for (char c : text + " ") {
        if (c == ' ' || c == '\n' || c == ',' || c == '(' || c == ')') {
            if (!current.empty()) textWords.push_back(current);
            current.clear();
        } else current += c;
    }

    WordForms forms = expandWordForms(DictionarySource::load(argv[1], argv[2]));
    std::vector<std::string> validWords, misspelledWords;
    size_t step = forms.accepted.size() / 20000 + 1;
    for (size_t i = 0; i < forms.accepted.size(); i += step) {
        std::string word(forms.accepted[i]);
        validWords.push_back(word);
        Text edited = decodeUtf8(word);
        edited[edited.size() / 2] = edited[edited.size() / 2] == U'ա' ? U'ո' : U'ա';
        misspelledWords.push_back(encodeUtf8(edited));
    }

    struct { const char *name; const std::vector<std::string> *words; } sets[] = {
        {"words of the sample text", &textWords}, {"valid word forms", &validWords}, {"forms with one wrong letter", &misspelledWords}};
    for (auto &set : sets) {
        printf("%s (%zu):\n", set.name, set.words->size());
        measureSpelling(ReferenceChecker::name, *set.words, [&](const std::string &word) { return reference.spell(word); });
        measureSpelling("fastspell", *set.words, [&](const std::string &word) { return dictionary->spell(word); });
    }
    return 0;
}
