// Worst cases of swipe reading, through the C interface the keyboard calls: for ordinary words and for paths and
// keys no finger draws, how long one reading takes, how much memory it holds at its peak, and what it reads.
//   swipe_stress <dictionary compiled with counts, as HayatarKeyboard/Dictionaries/hayatar_hy.fspl>
#include "fastspell.h"
#include "../src/swipe.h"
#include "../src/text.h"
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <limits>
#include <malloc/malloc.h>
#include <new>
#include <random>
#include <string>
#include <vector>

#if defined(__has_feature)
#if __has_feature(address_sanitizer)
#define SANITIZED 1
#endif
#endif

static size_t heapInUse = 0, heapPeak = 0;

// Counts the heap in use; left to the sanitizer in its build, which checks every allocation itself.
#ifndef SANITIZED
void *operator new(size_t size) {
    void *block = malloc(std::max<size_t>(size, 1));
    if (!block) throw std::bad_alloc();
    heapInUse += malloc_size(block);
    heapPeak = std::max(heapPeak, heapInUse);
    return block;
}
void *operator new[](size_t size) { return operator new(size); }
void operator delete(void *block) noexcept {
    if (!block) return;
    heapInUse -= malloc_size(block);
    free(block);
}
void operator delete[](void *block) noexcept { operator delete(block); }
void operator delete(void *block, size_t) noexcept { operator delete(block); }
void operator delete[](void *block, size_t) noexcept { operator delete(block); }
#endif

using fastspell::CodePoint;

// The median of the slowest case on the macOS builder (an Apple M1 Pro virtual machine, -O2) is about 40 ms.
constexpr double slowestAllowedMilliseconds = 250;
#ifndef SANITIZED
// What a reading may hold at its peak: a fixed part, and its copies of the path.
constexpr size_t largestPeakBytes = 1 << 20;
constexpr size_t peakBytesPerPoint = 64;
#endif
constexpr size_t wordsToAskFor = 4;
constexpr double keyWidth = 39.5, rowHeight = 54;
constexpr double notANumber = std::numeric_limits<double>::quiet_NaN();
constexpr double infinity = std::numeric_limits<double>::infinity();

static int failureCount = 0;

static void expect(bool condition, const std::string &what) {
    if (condition) return;
    failureCount++;
    printf("  FAILED: %s\n", what.c_str());
}

struct Key {
    std::string letter;
    double x;
    double y;
};

// Hayatar's phonetic layout as the keyboard sends it, in points of an iPhone in portrait.
static std::vector<Key> phoneticKeys() {
    std::vector<Key> keys;
    const char *rows[] = {"էթփձջրչճժծ", "քոեռտըւիօպ", "ասդֆգհյկլխ", "զղցվբնմշ"};
    for (size_t row = 0; row < 4; row++) {
        fastspell::Text letters = fastspell::decodeUtf8(rows[row]);
        double start = row == 3 ? keyWidth * 1.5 : keyWidth * 0.5;
        for (size_t column = 0; column < letters.size(); column++) {
            keys.push_back({fastspell::encodeUtf8(fastspell::Text(1, letters[column])), start + keyWidth * double(column), rowHeight * (double(row) + 0.5)});
        }
    }
    return keys;
}

using Path = std::vector<fastspell_point>;

// Straight from corner to corner, a point every `step` points, as touches arrive from a moving finger.
static Path pathAlong(const std::vector<fastspell_point> &corners, double step) {
    Path path;
    for (size_t i = 0; i + 1 < corners.size(); i++) {
        double span = std::hypot(corners[i + 1].x - corners[i].x, corners[i + 1].y - corners[i].y);
        size_t steps = std::max<size_t>(1, size_t(span / step));
        for (size_t s = 0; s < steps; s++) {
            double share = double(s) / double(steps);
            path.push_back({corners[i].x + (corners[i + 1].x - corners[i].x) * share, corners[i].y + (corners[i + 1].y - corners[i].y) * share, 0});
        }
    }
    if (!corners.empty()) path.push_back(corners.back());
    for (size_t i = 0; i < path.size(); i++) path[i].time = double(i) / 120;
    return path;
}

static fastspell_point centreOf(const std::vector<Key> &keys, CodePoint letter) {
    std::string wanted = fastspell::encodeUtf8(fastspell::Text(1, letter));
    for (const Key &key : keys) if (key.letter == wanted) return {key.x, key.y, 0};
    fprintf(stderr, "no key for a letter of the test\n");
    exit(2);
}

// Through the keys of `word`, each turning point off its key's centre by up to `sloppiness` key widths.
static Path pathThrough(const std::vector<Key> &keys, const std::string &word, double step = 3, double sloppiness = 0, unsigned seed = 1) {
    std::mt19937 random(seed);
    std::uniform_real_distribution<double> offset(-sloppiness * keyWidth, sloppiness * keyWidth);
    std::vector<fastspell_point> corners;
    for (CodePoint letter : fastspell::decodeUtf8(word)) {
        fastspell_point centre = centreOf(keys, letter);
        if (sloppiness > 0) { centre.x += offset(random); centre.y += offset(random); }
        corners.push_back(centre);
    }
    return pathAlong(corners, step);
}

static Path tourOfEveryKey(const std::vector<Key> &keys, unsigned seed, double step = 3) {
    std::vector<fastspell_point> corners;
    for (const Key &key : keys) corners.push_back({key.x, key.y, 0});
    std::shuffle(corners.begin(), corners.end(), std::mt19937(seed));
    return pathAlong(corners, step);
}

// From the middle of the keyboard in steps of `stepInKeys` in random directions, kept within a box around the middle.
static Path randomWalk(unsigned seed, size_t turns, double stepInKeys, double halfWidthInKeys, double halfHeightInRows) {
    std::mt19937 random(seed);
    std::uniform_real_distribution<double> angle(0, 2 * M_PI);
    std::vector<fastspell_point> corners{{5 * keyWidth, 2 * rowHeight, 0}};
    for (size_t i = 0; i < turns; i++) {
        double direction = angle(random);
        fastspell_point next = {corners.back().x + stepInKeys * keyWidth * std::cos(direction), corners.back().y + stepInKeys * rowHeight * std::sin(direction), 0};
        next.x = std::clamp(next.x, (5 - halfWidthInKeys) * keyWidth, (5 + halfWidthInKeys) * keyWidth);
        next.y = std::clamp(next.y, (2 - halfHeightInRows) * rowHeight, (2 + halfHeightInRows) * rowHeight);
        corners.push_back(next);
    }
    return pathAlong(corners, 3);
}

static Path zigZagOverEveryRow(size_t rounds) {
    std::vector<fastspell_point> corners;
    for (size_t round = 0; round < rounds; round++) {
        for (size_t row = 0; row < 4; row++) {
            double y = rowHeight * (double(row) + 0.5);
            bool rightwards = (row + round) % 2 == 0;
            corners.push_back({rightwards ? keyWidth * 0.5 : keyWidth * 9.5, y, 0});
            corners.push_back({rightwards ? keyWidth * 9.5 : keyWidth * 0.5, y, 0});
        }
    }
    return pathAlong(corners, 3);
}

static Path circle(double turns) {
    std::vector<fastspell_point> corners;
    size_t count = size_t(turns * 72);
    for (size_t i = 0; i <= count; i++) {
        double angle = 2 * M_PI * double(i) / 72;
        corners.push_back({5 * keyWidth + 1.5 * rowHeight * std::cos(angle), 2 * rowHeight + 1.5 * rowHeight * std::sin(angle), 0});
    }
    return pathAlong(corners, 3);
}

// Back and forth within `reach` points of `centre`.
static Path scribbleAround(fastspell_point centre, double reach, size_t strokes) {
    std::vector<fastspell_point> corners;
    for (size_t i = 0; i < strokes; i++) corners.push_back({centre.x + (i % 2 == 0 ? -reach : reach), centre.y + (i % 4 < 2 ? -reach : reach) * 0.6, 0});
    return pathAlong(corners, std::min(3.0, reach / 5));
}

static Path repeated(fastspell_point point, size_t count) { return Path(count, point); }

static Path withPointAt(Path path, size_t index, double x, double y) {
    path[index].x = x;
    path[index].y = y;
    return path;
}

static std::vector<Key> keysMoved(std::vector<Key> keys, double scale, double shift) {
    for (Key &key : keys) { key.x = key.x * scale + shift; key.y = key.y * scale + shift; }
    return keys;
}

static Path pathMoved(Path path, double scale, double shift) {
    for (fastspell_point &point : path) { point.x = point.x * scale + shift; point.y = point.y * scale + shift; }
    return path;
}


struct Reading {
    std::vector<std::string> words;
    double milliseconds;
    size_t peakBytes;
};

static void collect(const char *word, void *context) { static_cast<std::vector<std::string> *>(context)->push_back(word); }

static Reading readTimed(const fastspell_dictionary *dictionary, const std::vector<Key> &keys, const Path &path, size_t limit) {
    std::vector<fastspell_key> swipeKeys;
    for (const Key &key : keys) swipeKeys.push_back({key.letter.c_str(), key.x, key.y});
    Reading reading{};
    reading.words.reserve(64);
    size_t heapBefore = heapInUse;
    heapPeak = heapInUse;
    auto started = std::chrono::steady_clock::now();
    fastspell_swipe(dictionary, swipeKeys.data(), swipeKeys.size(), path.data(), path.size(), limit, collect, &reading.words);
    reading.milliseconds = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - started).count();
    reading.peakBytes = heapPeak - heapBefore;
    return reading;
}

enum class Expected { anything, nothing, firstWord, words };

struct Case {
    std::string name;
    std::vector<Key> keys;
    Path path;
    Expected expected = Expected::anything;
    std::vector<std::string> words = {};
    size_t limit = wordsToAskFor;
};

static std::string firstOf(const std::vector<std::string> &words) { return words.empty() ? "nothing" : words[0]; }

static std::string listed(const std::vector<std::string> &words) {
    std::string list;
    for (const std::string &word : words) list += (list.empty() ? "" : ", ") + word;
    return list;
}

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "usage: swipe_stress <dictionary compiled with counts>\n"); return 2; }
    fastspell_dictionary *dictionary = fastspell_open(argv[1]);
    if (!dictionary) { fprintf(stderr, "cannot open %s\n", argv[1]); return 1; }
    const std::vector<Key> keys = phoneticKeys();
    const Path pathOfHamar = pathThrough(keys, "համար");
    const fastspell_point onAKey = centreOf(keys, U'ա');
    const std::vector<Key> keysAtOneSpot = keysMoved(keys, 0, 100);

    std::vector<Case> cases;
    // The words read before the reading's work was bounded (2026-12-28); the second to fourth fill the suggestion bar.
    const std::vector<std::vector<std::string>> wordsRead = {
        {"համար", "համարը", "համառը", "բանասեր"},
        {"հետո", "հետք", "գետտո", "վետո"},
        {"ժամանակ", "ժամանակի", "ժամանամ", "ժամանակն"},
        {"թվականին", "թվականինն", "թվանշանին", "եղանակին"},
        {"հայերեն", "հայերենն", "բասկերեն", "գահերեցն"},
        {"միջազգային", "միջազգայինն", "միջաստղային", "կիթառային"},
        {"կառավարության", "կառավարությանն", "կառավարչության", "կառավարությամբ"},
        {"համապատասխանաբար", "բեմականացմանը", "բացահայտողները", "բացահայտմանը"},
    };
    for (const std::vector<std::string> &words : wordsRead) {
        cases.push_back({"word " + words[0], keys, pathThrough(keys, words[0]), Expected::words, words});
    }
    const std::vector<std::vector<std::string>> sloppyWordsRead = {
        {"կառավարության", "կառավարությանն", "կառավարչության", "կառավարությամբ"},
        {"կառավարության", "կառավարությանն", "կառավարչության", "կառավարությամբ"},
        {"համապատասխանաբար", "կհամապատասխաներ", "կազմակերպողներ", "կազմակերպողները"},
        {"համապատասխանաբար", "բեմականացմանը", "բազմապատկմանը", "բադակտուցները"},
    };
    for (size_t i = 0; i < sloppyWordsRead.size(); i++) {
        unsigned seed = unsigned(i % 2 + 1);
        cases.push_back({"sloppy " + sloppyWordsRead[i][0] + " " + std::to_string(seed), keys, pathThrough(keys, sloppyWordsRead[i][0], 3, 0.5, seed),
                         Expected::words, sloppyWordsRead[i]});
    }
    for (unsigned seed : {1u, 2u, 3u}) cases.push_back({"tour of every key " + std::to_string(seed), keys, tourOfEveryKey(keys, seed)});
    cases.push_back({"tour of every key, every word asked", keys, tourOfEveryKey(keys, 1), Expected::anything, {}, std::numeric_limits<size_t>::max()});
    cases.push_back({"random walk of 200 turns", keys, randomWalk(1, 200, 1, 5, 2)});
    cases.push_back({"random walk of 60 short turns", keys, randomWalk(1, 60, 0.7, 5, 2)});
    cases.push_back({"scribble over the middle nine keys", keys, randomWalk(2, 60, 0.7, 1.5, 1.5)});
    cases.push_back({"zig-zag over every row twice", keys, zigZagOverEveryRow(2)});
    cases.push_back({"circle", keys, circle(1)});
    cases.push_back({"circle five times", keys, circle(5)});
    cases.push_back({"scribble on one key", keys, scribbleAround(onAKey, 15, 400)});
    cases.push_back({"still, 2000 points", keys, repeated(onAKey, 2000), Expected::nothing});
    cases.push_back({"no points", keys, {}, Expected::nothing});
    cases.push_back({"one point", keys, repeated(onAKey, 1), Expected::nothing});
    cases.push_back({"two identical points", keys, repeated(onAKey, 2), Expected::nothing});
    cases.push_back({"word in 60000 points", keys, pathThrough(keys, "համապատասխանաբար", 0.05), Expected::words, wordsRead.back()});
    cases.push_back({"tour in 60000 points", keys, tourOfEveryKey(keys, 1, 0.1)});
    cases.push_back({"word with a NaN point", keys, withPointAt(pathOfHamar, pathOfHamar.size() / 2, notANumber, notANumber), Expected::firstWord, {"համար"}});
    cases.push_back({"word with an infinite point", keys, withPointAt(pathOfHamar, pathOfHamar.size() / 2, infinity, -infinity), Expected::firstWord, {"համար"}});
    cases.push_back({"word starting at NaN", keys, withPointAt(pathOfHamar, 0, notANumber, 0), Expected::firstWord, {"համար"}});
    cases.push_back({"only NaN points", keys, repeated({notANumber, notANumber, 0}, 50), Expected::nothing});
    cases.push_back({"path at 1e300", keys, pathMoved(pathOfHamar, 1, 1e300), Expected::nothing});
    cases.push_back({"path from -1e308 to 1e308", keys, {{-1e308, -1e308, 0}, {1e308, 1e308, 0}, {-1e308, 1e308, 0}}, Expected::nothing});
    cases.push_back({"path far below the keys", keys, pathMoved(pathOfHamar, 1, -1e5), Expected::nothing});
    cases.push_back({"keys and path shifted by -1e6", keysMoved(keys, 1, -1e6), pathMoved(pathOfHamar, 1, -1e6), Expected::firstWord, {"համար"}});
    cases.push_back({"keys and path scaled by 2^-1000", keysMoved(keys, std::ldexp(1, -1000), 0), pathMoved(pathOfHamar, std::ldexp(1, -1000), 0),
                     Expected::firstWord, {"համար"}});
    cases.push_back({"keys and path scaled by 2^1000", keysMoved(keys, std::ldexp(1, 1000), 0), pathMoved(pathOfHamar, std::ldexp(1, 1000), 0),
                     Expected::firstWord, {"համար"}});
    cases.push_back({"no keys", {}, pathOfHamar, Expected::nothing});
    cases.push_back({"one key", {Key{"ա", onAKey.x, onAKey.y}}, pathThrough(keys, "աֆա")});
    std::vector<Key> doubled = keys;
    doubled.insert(doubled.end(), keys.begin(), keys.end());
    cases.push_back({"every key twice", doubled, pathOfHamar, Expected::firstWord, {"համար"}});
    std::vector<Key> hundredfold;
    for (size_t i = 0; i < 100; i++) hundredfold.insert(hundredfold.end(), keys.begin(), keys.end());
    cases.push_back({"every key 100 times", hundredfold, pathOfHamar, Expected::firstWord, {"համար"}});
    const Path scribbleAtTheSpot = scribbleAround({100, 100, 0}, 1, 400), shortPathAtTheSpot = {{100, 100, 0}, {100.6, 100, 0}};
    cases.push_back({"every key at one spot", keysAtOneSpot, scribbleAtTheSpot});
    cases.push_back({"every key at one spot, a short path", keysAtOneSpot, shortPathAtTheSpot});
    std::vector<Key> oneKeyAtNaN = keys;
    oneKeyAtNaN[0].x = notANumber;
    cases.push_back({"a key at NaN", oneKeyAtNaN, pathOfHamar, Expected::firstWord, {"համար"}});
    std::vector<Key> oneKeyAtInfinity = keys;
    oneKeyAtInfinity[0].y = infinity;
    cases.push_back({"a key at infinity", oneKeyAtInfinity, pathOfHamar, Expected::firstWord, {"համար"}});
    cases.push_back({"every key at NaN", keysMoved(keys, notANumber, 0), pathOfHamar, Expected::nothing});
    // Keys 1e-300 apart make the pitch so small that a key and a path at 1e10 are infinitely far out once scaled.
    std::vector<Key> oneKeyBeyondScale = keysMoved(keys, 1e-300, 0);
    oneKeyBeyondScale[20] = {"ա", 1e10, 1e10};
    Path beyondScale;
    for (size_t i = 0; i < 200; i++) beyondScale.push_back({1e10 + 1e-4 * double(i), 1e10, 0});
    cases.push_back({"a key and the path too far out to scale", oneKeyBeyondScale, beyondScale, Expected::nothing});

#ifdef SANITIZED
    const size_t repeats = 1;
#else
    const size_t repeats = 5;
#endif
    printf("%-42s %7s %5s %10s %10s %10s  %s\n", "case", "points", "keys", "median ms", "worst ms", "peak KB", "first word");
    double slowest = 0;
    std::string slowestCase;
    for (const Case &test : cases) {
        std::vector<double> times;
        size_t peakBytes = 0;
        Reading reading;
        for (size_t i = 0; i < repeats; i++) {
            reading = readTimed(dictionary, test.keys, test.path, test.limit);
            times.push_back(reading.milliseconds);
            peakBytes = std::max(peakBytes, reading.peakBytes);
        }
        std::sort(times.begin(), times.end());
        double median = times[times.size() / 2];
        printf("%-42s %7zu %5zu %10.2f %10.2f %10.1f  %s (%zu)\n", test.name.c_str(), test.path.size(), test.keys.size(), median, times.back(),
               double(peakBytes) / 1024, firstOf(reading.words).c_str(), reading.words.size());
        fflush(stdout);
        if (median > slowest) { slowest = median; slowestCase = test.name; }
        expect(reading.words.size() <= std::min(test.limit, fastspell::maximumSwipeWords), test.name + ": no more words than asked for, nor than a reading gives");
        std::vector<std::string> distinct = reading.words;
        std::sort(distinct.begin(), distinct.end());
        expect(std::adjacent_find(distinct.begin(), distinct.end()) == distinct.end(), test.name + ": every word once, got " + listed(reading.words));
#ifndef SANITIZED
        expect(peakBytes <= largestPeakBytes + peakBytesPerPoint * test.path.size(), test.name + ": holds " + std::to_string(peakBytes / 1024) + " KB at its peak");
#endif
        switch (test.expected) {
        case Expected::anything: break;
        case Expected::nothing: expect(reading.words.empty(), test.name + " reads as nothing, got " + listed(reading.words)); break;
        case Expected::firstWord: expect(firstOf(reading.words) == test.words[0], test.name + " reads as " + test.words[0] + ", got " + listed(reading.words)); break;
        case Expected::words: expect(reading.words == test.words, test.name + " reads as " + listed(test.words) + ", got " + listed(reading.words)); break;
        }
    }
    printf("slowest median: %.1f ms (%s), allowed %.0f ms\n", slowest, slowestCase.c_str(), slowestAllowedMilliseconds);
#ifndef SANITIZED
    expect(slowest <= slowestAllowedMilliseconds, "no reading takes longer than " + std::to_string(int(slowestAllowedMilliseconds)) + " ms");
#endif

    // Also where the work runs out: the first two paths need more than a reading may do.
    for (const auto &[pathKeys, path] : std::vector<std::pair<std::vector<Key>, Path>>{
             {keysAtOneSpot, scribbleAtTheSpot}, {keysAtOneSpot, shortPathAtTheSpot}, {keys, tourOfEveryKey(keys, 3)},
             {keys, pathThrough(keys, "համապատասխանաբար", 3, 0.5, 2)}}) {
        std::vector<std::string> most = readTimed(dictionary, pathKeys, path, fastspell::maximumSwipeWords).words;
        for (size_t limit : {1, 2, 4, 8, 16}) {
            std::vector<std::string> fewer = readTimed(dictionary, pathKeys, path, limit).words;
            expect(fewer.size() == std::min(limit, most.size()) && std::equal(fewer.begin(), fewer.end(), most.begin()),
                   "the words read for " + std::to_string(limit) + " are the first of those for 32, got " + listed(fewer) + " and " + listed(most));
        }
    }
    fastspell_close(dictionary);
    printf("swipe_stress: %s\n", failureCount == 0 ? "passed" : "FAILED");
    return failureCount == 0 ? 0 : 1;
}
