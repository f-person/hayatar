// Native benchmark of the Hunspell copy vendored in Armenian/Hunspell, driven the way the keyboard drives it:
// construct Hunspell(aff, dic), then call suggest() once per typed prefix of a word.
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>
#include <mach/mach.h>
#include "hunspell.h"

static double nowMilliseconds() {
    using namespace std::chrono;
    return duration<double, std::milli>(steady_clock::now().time_since_epoch()).count();
}

static double footprintMegabytes() {
    task_vm_info_data_t info;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count) != KERN_SUCCESS) return -1;
    return info.phys_footprint / 1048576.0;
}

static std::vector<std::string> codePoints(const std::string &text) {
    std::vector<std::string> result;
    for (size_t i = 0; i < text.size();) {
        unsigned char lead = text[i];
        size_t length = lead < 0x80 ? 1 : lead < 0xE0 ? 2 : lead < 0xF0 ? 3 : 4;
        result.push_back(text.substr(i, length));
        i += length;
    }
    return result;
}

static std::string joined(const std::vector<std::string> &points) {
    std::string result;
    for (const std::string &point : points) result += point;
    return result;
}

// KeyboardKit 7.9.7's default String.wordDelimiters, which hayatar leaves unchanged.
static bool isWordDelimiter(const std::string &point) {
    return point.size() == 1 && strchr("!.?,;:()[]{}<> \n", point[0]) != NULL;
}

static unsigned codePointOf(const std::string &point) {
    return point.size() == 2 ? (((unsigned char)point[0] & 0x1F) << 6) | ((unsigned char)point[1] & 0x3F) : (unsigned char)point[0];
}

static std::string twoByteUtf8(unsigned codePoint) {
    std::string result;
    result += (char)(0xC0 | (codePoint >> 6));
    result += (char)(0x80 | (codePoint & 0x3F));
    return result;
}

static bool isUppercaseArmenian(const std::string &point) {
    unsigned codePoint = point.size() == 2 ? codePointOf(point) : 0;
    return codePoint >= 0x531 && codePoint <= 0x556;
}

static bool isArmenianLetter(const std::string &point) {
    unsigned codePoint = point.size() == 2 ? codePointOf(point) : 0;
    return (codePoint >= 0x531 && codePoint <= 0x556) || (codePoint >= 0x561 && codePoint <= 0x587);
}

static std::string lowercased(const std::string &point) {
    return isUppercaseArmenian(point) ? twoByteUtf8(codePointOf(point) + 0x30) : point;
}

// AutocompleteOperation.main: text.lowercased().replacingOccurrences(of: "եւ", with: "և")
static std::string normalisedForLookup(const std::vector<std::string> &fragment) {
    std::string result;
    for (size_t i = 0; i < fragment.size(); i++) {
        std::string lower = lowercased(fragment[i]);
        if (codePointOf(lower) == 0x565 && i + 1 < fragment.size() && codePointOf(lowercased(fragment[i + 1])) == 0x582) {
            result += twoByteUtf8(0x587);
            i++;
        } else {
            result += lower;
        }
    }
    return result;
}

static std::string capitalised(const std::string &word) {
    std::vector<std::string> points = codePoints(word);
    if (points.empty()) return word;
    unsigned codePoint = points[0].size() == 2 ? codePointOf(points[0]) : 0;
    if (codePoint >= 0x561 && codePoint <= 0x586) points[0] = twoByteUtf8(codePoint - 0x30);
    return joined(points);
}

// Armenian lowercase letters are U+0561..U+0587: UTF-8 D5 A1..D5 BF and D6 80..D6 87.
static bool isLowercaseArmenianWord(const std::vector<std::string> &points) {
    for (const std::string &point : points) {
        if (point.size() != 2) return false;
        unsigned char first = point[0], second = point[1];
        bool isLetter = (first == 0xD5 && second >= 0xA1) || (first == 0xD6 && second >= 0x80 && second <= 0x87);
        if (!isLetter) return false;
    }
    return true;
}

static std::vector<std::string> sampleStems(const char *dictionaryPath, size_t wanted) {
    std::ifstream file(dictionaryPath);
    std::string line;
    std::vector<std::string> stems;
    std::getline(file, line);
    while (std::getline(file, line)) {
        size_t end = line.find_first_of("/\t \r");
        std::string stem = line.substr(0, end);
        std::vector<std::string> points = codePoints(stem);
        if (points.size() >= 4 && points.size() <= 12 && isLowercaseArmenianWord(points)) stems.push_back(stem);
    }
    std::vector<std::string> sample;
    size_t step = stems.size() / wanted;
    for (size_t i = step / 2; i < stems.size() && sample.size() < wanted; i += step) sample.push_back(stems[i]);
    return sample;
}

static int timedSuggest(Hunspell &checker, const std::string &text, double &milliseconds) {
    char **list = NULL;
    double start = nowMilliseconds();
    int count = checker.suggest(&list, text.c_str());
    milliseconds = nowMilliseconds() - start;
    checker.free_list(&list, count);
    return count;
}

int main(int argc, char **argv) {
    if (argc < 5) {
        fprintf(stderr, "usage: bench <load|typing|typos|corrections|reload|spin> <name> <aff> <dic> [count]  |  bench text <name> <aff> <dic> <text file> <type|pick> <maximum rank>\n");
        return 2;
    }
    std::string mode = argv[1];
    const char *name = argv[2], *affixPath = argv[3], *dictionaryPath = argv[4];
    size_t count = argc > 5 && mode != "text" ? strtoul(argv[5], NULL, 10) : 200;

    if (mode == "load") {
        // One process per measurement: footprint before, load time, footprint after.
        double before = footprintMegabytes();
        double start = nowMilliseconds();
        Hunspell *checker = new Hunspell(affixPath, dictionaryPath);
        double loadMilliseconds = nowMilliseconds() - start;
        double after = footprintMegabytes();
        printf("load,%s,%.2f,%.2f,%.2f\n", name, loadMilliseconds, before, after);
        delete checker;
        return 0;
    }

    if (mode == "reload") {
        // The keyboard builds a new checker for every keyboard view controller.
        for (size_t i = 0; i < count; i++) {
            double start = nowMilliseconds();
            Hunspell *checker = new Hunspell(affixPath, dictionaryPath);
            double loadMilliseconds = nowMilliseconds() - start;
            double loaded = footprintMegabytes();
            delete checker;
            printf("reload,%s,%zu,%.2f,%.2f,%.2f\n", name, i + 1, loadMilliseconds, loaded, footprintMegabytes());
        }
        return 0;
    }

    Hunspell checker(affixPath, dictionaryPath);
    std::vector<std::string> stems = sampleStems(dictionaryPath, count);

    if (mode == "typing") {
        // Every prefix of every sampled word, as typed letter by letter.
        double footprintStart = footprintMegabytes();
        for (const std::string &stem : stems) {
            std::vector<std::string> points = codePoints(stem);
            std::string prefix;
            for (size_t i = 0; i < points.size(); i++) {
                prefix += points[i];
                double milliseconds;
                int isCorrect = checker.spell(prefix.c_str());
                int suggestions = timedSuggest(checker, prefix, milliseconds);
                printf("typing,%s,%zu,%zu,%d,%d,%.3f\n", name, i + 1, points.size(), isCorrect ? 1 : 0, suggestions, milliseconds);
            }
        }
        fprintf(stderr, "footprint,%s,typing,%.2f,%.2f\n", name, footprintStart, footprintMegabytes());
        return 0;
    }

    if (mode == "typos") {
        // Whole words with one letter replaced by its neighbour in the alphabet.
        for (const std::string &stem : stems) {
            std::vector<std::string> points = codePoints(stem);
            size_t position = points.size() / 2;
            std::string &point = points[position];
            point[1] = (unsigned char)point[1] == 0xBF ? (char)0xA1 : point[1] + 1;
            if ((unsigned char)point[0] == 0xD6 && (unsigned char)point[1] > 0x86) point[1] = (char)0x80;
            std::string typo;
            for (const std::string &part : points) typo += part;
            double milliseconds;
            int isCorrect = checker.spell(typo.c_str());
            int suggestions = timedSuggest(checker, typo, milliseconds);
            printf("typos,%s,%zu,%d,%d,%.3f\n", name, points.size(), isCorrect ? 1 : 0, suggestions, milliseconds);
        }
        return 0;
    }

    if (mode == "corrections") {
        // Replaces one letter, then two, in each sampled word and reports where the intended word is offered (0 = absent).
        for (const std::string &stem : stems) {
            for (int wrongLetters = 1; wrongLetters <= 2; wrongLetters++) {
                std::vector<std::string> points = codePoints(stem);
                for (int letter = 1; letter <= wrongLetters; letter++) {
                    std::string &point = points[points.size() * letter / (wrongLetters + 1)];
                    unsigned codePoint = codePointOf(point);
                    point = twoByteUtf8(codePoint >= 0x586 ? 0x561 : codePoint + 1);
                }
                std::string typo = joined(points);
                if (checker.spell(typo.c_str())) continue;
                char **list = NULL;
                int count = checker.suggest(&list, typo.c_str());
                int rank = 0;
                for (int i = 0; i < count && rank == 0; i++) if (stem == list[i]) rank = i + 1;
                checker.free_list(&list, count);
                printf("corrections,%s,%d,%d,%d\n", name, wrongLetters, count, rank);
            }
        }
        return 0;
    }

    if (mode == "spin") {
        // Keeps suggesting for `count` seconds so an external sampler can profile it.
        double deadline = nowMilliseconds() + count * 1000.0;
        size_t calls = 0;
        while (nowMilliseconds() < deadline) {
            for (const std::string &stem : stems) {
                std::vector<std::string> points = codePoints(stem);
                std::string prefix;
                for (const std::string &point : points) {
                    prefix += point;
                    double milliseconds;
                    timedSuggest(checker, prefix, milliseconds);
                    calls++;
                }
                if (nowMilliseconds() >= deadline) break;
            }
        }
        fprintf(stderr, "spin,%s,%zu calls\n", name, calls);
        return 0;
    }

    if (mode == "text") {
        // Replays a text keystroke by keystroke with the app's rules: the lookup text is KeyboardKit's current
        // word, normalised as AutocompleteOperation does; in pick mode the intended word is taken from the bar
        // as soon as it is among the first `maximumRank` suggestions.
        if (argc < 8) { fprintf(stderr, "text mode needs: <text file> <type|pick> <maximum rank>\n"); return 2; }
        std::ifstream file(argv[5]);
        std::string text((std::istreambuf_iterator<char>(file)), std::istreambuf_iterator<char>());
        while (!text.empty() && text.back() == '\n') text.pop_back();
        bool picks = std::string(argv[6]) == "pick";
        size_t maximumRank = strtoul(argv[7], NULL, 10);
        std::vector<std::string> points = codePoints(text);
        size_t keystrokes = 0, lookups = 0, pickCount = 0, lettersSaved = 0;
        double lookupMilliseconds = 0;
        for (size_t i = 0; i < points.size(); i++) {
            keystrokes++;
            size_t fragmentStart = i + 1;
            while (fragmentStart > 0 && !isWordDelimiter(points[fragmentStart - 1])) fragmentStart--;
            std::vector<std::string> fragment(points.begin() + fragmentStart, points.begin() + i + 1);
            if (fragment.empty()) { printf("text,%s,%s,%zu,0,0,0,0.000,0,0\n", name, argv[6], i); continue; }

            std::string typed = joined(fragment);
            std::string normalised = normalisedForLookup(fragment);
            double milliseconds;
            int isCorrect = checker.spell(normalised.c_str());
            char **list = NULL;
            double start = nowMilliseconds();
            int suggestionCount = checker.suggest(&list, normalised.c_str());
            milliseconds = nowMilliseconds() - start;
            lookups++;
            lookupMilliseconds += milliseconds;

            std::vector<std::string> shown;
            bool startsUppercase = isUppercaseArmenian(fragment[0]);
            for (int s = 0; s < suggestionCount; s++) shown.push_back(startsUppercase ? capitalised(list[s]) : std::string(list[s]));
            checker.free_list(&list, suggestionCount);
            bool hasTyped = false;
            for (const std::string &entry : shown) if (entry == typed) hasTyped = true;
            if (!hasTyped) shown.insert(shown.begin(), typed);

            size_t targetEnd = i + 1;
            while (targetEnd < points.size() && !isWordDelimiter(points[targetEnd])) targetEnd++;
            while (targetEnd > i + 1 && !isArmenianLetter(points[targetEnd - 1])) targetEnd--;
            std::string target = joined(std::vector<std::string>(points.begin() + fragmentStart, points.begin() + targetEnd));
            size_t rank = 0;
            for (size_t s = 0; s < shown.size(); s++) if (shown[s] == target) { rank = s + 1; break; }

            bool picked = picks && targetEnd > i + 1 && rank >= 1 && rank <= maximumRank;
            printf("text,%s,%s,%zu,%zu,%d,%d,%.3f,%zu,%d\n", name, argv[6], i, fragment.size(), isCorrect ? 1 : 0, suggestionCount, milliseconds, rank, picked ? 1 : 0);
            if (picked) {
                keystrokes++;
                pickCount++;
                lettersSaved += targetEnd - (i + 1);
                i = targetEnd - 1;
                if (targetEnd < points.size() && points[targetEnd] == " ") { i = targetEnd; lettersSaved++; }
            }
        }
        fprintf(stderr, "summary,%s,%s,characters=%zu,keystrokes=%zu,picks=%zu,characters_saved=%zu,lookups=%zu,lookup_ms_total=%.1f,footprint_mb=%.2f\n",
                name, argv[6], points.size(), keystrokes, pickCount, lettersSaved, lookups, lookupMilliseconds, footprintMegabytes());
        return 0;
    }

    fprintf(stderr, "unknown mode %s\n", mode.c_str());
    return 2;
}
