// Fixed expectations for word-use levels and swipe reading.
//   swipe <dictionary compiled with counts> <dictionary compiled without counts>
#include "../src/dictionary.h"
#include <cmath>
#include <cstdio>
#include <string>
#include <vector>

using namespace fastspell;

static int failureCount = 0;

static void expect(bool condition, const std::string &what) {
    if (condition) return;
    failureCount++;
    printf("  FAILED: %s\n", what.c_str());
}

// Hayatar's phonetic layout, one unit per key across and down.
static std::vector<SwipeKey> phoneticKeys() {
    std::vector<SwipeKey> keys;
    const char *rows[] = {"էթփձջրչճժծ", "քոեռտըւիօպ", "ասդֆգհյկլխ", "զղցվբնմշ"};
    for (size_t row = 0; row < 4; row++) {
        Text letters = decodeUtf8(rows[row]);
        for (size_t column = 0; column < letters.size(); column++) {
            keys.push_back({letters[column], double(column) + (row == 3 ? 1.5 : 0.5), double(row) + 0.5});
        }
    }
    return keys;
}

// A path straight from key to key of `spelled`, a point every fifth of a key.
static std::vector<SwipePoint> pathThrough(const std::vector<SwipeKey> &keys, const std::string &spelled) {
    std::vector<SwipePoint> turns;
    for (CodePoint character : decodeUtf8(spelled)) {
        for (const SwipeKey &key : keys) if (key.character == character) turns.push_back({key.x, key.y});
    }
    std::vector<SwipePoint> path;
    for (size_t i = 0; i + 1 < turns.size(); i++) {
        double span = std::hypot(turns[i + 1].x - turns[i].x, turns[i + 1].y - turns[i].y);
        int steps = std::max(1, int(span * 5));
        for (int step = 0; step < steps; step++) {
            double share = double(step) / steps;
            path.push_back({turns[i].x + (turns[i + 1].x - turns[i].x) * share, turns[i].y + (turns[i + 1].y - turns[i].y) * share});
        }
    }
    if (!turns.empty()) path.push_back(turns.back());
    return path;
}

static std::string firstOf(const std::vector<std::string> &words) { return words.empty() ? "nothing" : words[0]; }

int main(int argc, char **argv) {
    if (argc < 3) { fprintf(stderr, "usage: swipe <compiled with counts> <compiled without counts>\n"); return 2; }
    std::unique_ptr<Dictionary> counted = Dictionary::open(argv[1]);
    std::unique_ptr<Dictionary> uncounted = Dictionary::open(argv[2]);
    if (!counted || !uncounted) { fprintf(stderr, "cannot open the compiled dictionaries\n"); return 1; }
    std::vector<SwipeKey> keys = phoneticKeys();

    expect(counted->frequency("և") >= 14, "«և» is among the most used words");
    expect(counted->frequency("համար") > counted->frequency("բառարան"), "«համար» is used more than «բառարան»");
    expect(counted->frequency("բառարան") >= 1, "«բառարան» is used");
    expect(counted->frequency("Համար") == counted->frequency("համար"), "a capital at the start does not change the level");
    expect(counted->frequency("բառավան") == 0, "a word that is not one has no level");
    expect(uncounted->spell("եւ") && uncounted->frequency("եւ") == 0, "a dictionary without counts has no levels, not even for a word it knows");

    for (const char *word : {"համար", "հետո", "մասին", "ժամանակ", "թվականին", "հայերեն", "բառարան"}) {
        std::vector<std::string> read = counted->swipe(keys, pathThrough(keys, word), 3);
        expect(firstOf(read) == word, std::string("a path through the keys of «") + word + "» reads as it, got " + firstOf(read));
    }
    expect(firstOf(counted->swipe(keys, pathThrough(keys, "հայաստան"), 3)) == "Հայաստան", "a name is read with its capital");
    std::vector<std::string> withYev = counted->swipe(keys, pathThrough(keys, "նաեւ"), 3);
    expect(firstOf(withYev) == "նաև", "«և» is slid as «եւ», got " + firstOf(withYev));
    std::vector<std::string> asItSounds = counted->swipe(keys, pathThrough(keys, "նաեվ"), 3);
    expect(firstOf(asItSounds) == "նաև", "«և» is also slid as «եվ», got " + firstOf(asItSounds));
    expect(counted->swipe(keys, pathThrough(keys, "անն"), 3) == counted->swipe(keys, pathThrough(keys, "ան"), 3), "a doubled letter needs no extra movement");

    expect(counted->swipe(keys, {{0.5, 0.5}, {0.6, 0.5}}, 3).empty(), "a path shorter than half a key reads as nothing");
    expect(counted->swipe(keys, {}, 3).empty(), "no path reads as nothing");
    expect(counted->swipe(keys, pathThrough(keys, "համար"), 0).empty(), "a limit of none gives none");
    expect(counted->swipe({}, pathThrough(keys, "համար"), 3).empty(), "no keys read as nothing");
    expect(uncounted->swipe(keys, pathThrough(keys, "համար"), 3).empty(), "a dictionary without counts reads nothing");
    expect(counted->swipe(keys, pathThrough(keys, "համար"), 2).size() <= 2, "no more words than asked for");

    printf("swipe: %s\n", failureCount == 0 ? "passed" : "FAILED");
    return failureCount == 0 ? 0 : 1;
}
