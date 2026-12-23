// fastspell-swipe-quality <dictionary.fspl> <counts.tsv> [words to try] [noise in pitches]
// Draws a made-up finger path for the most used words of the counted text on Hayatar's phonetic layout and
// reports how often the recogniser reads the word back first, and within its first three. The path goes from
// key to key with each turning point off its key's centre by random noise, its corners rounded, and a point about
// every sixth of a key. These are not recordings of fingers; the figures compare versions of the recogniser.
#include "../src/dictionary.h"
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <random>
#include <string>
#include <vector>

using namespace fastspell;

int main(int argc, char **argv) {
    if (argc < 3) { fprintf(stderr, "usage: fastspell-swipe-quality <dictionary.fspl> <counts.tsv> [words] [noise]\n"); return 2; }
    std::unique_ptr<Dictionary> dictionary = Dictionary::open(argv[1]);
    if (!dictionary) { fprintf(stderr, "cannot open %s\n", argv[1]); return 1; }
    if (const char *value = getenv("REACH")) swipeWeights().anchorReach = atof(value);
    if (const char *value = getenv("DETOUR")) swipeWeights().detour = atof(value);
    if (const char *value = getenv("BEND")) swipeWeights().bend = atof(value);
    if (const char *value = getenv("BONUS")) swipeWeights().bonusPerFrequencyLevel = atof(value);
    size_t wanted = argc > 3 ? size_t(atoi(argv[3])) : 2000;
    double noise = argc > 4 ? atof(argv[4]) : 0.25;

    const double keyWidth = 39.5, rowHeight = 54;
    std::vector<SwipeKey> keys;
    const char *rows[] = {"էթփձջրչճժծ", "քոեռտըւիօպ", "ասդֆգհյկլխ", "զղցվբնմշ"};
    for (size_t row = 0; row < 4; row++) {
        Text letters = decodeUtf8(rows[row]);
        double start = row == 3 ? keyWidth * 1.5 : keyWidth * 0.5;
        for (size_t column = 0; column < letters.size(); column++) keys.push_back({letters[column], start + keyWidth * double(column), rowHeight * (double(row) + 0.5)});
    }
    auto centreOf = [&](CodePoint character, SwipePoint &centre) {
        for (const SwipeKey &key : keys) if (key.character == character) { centre = {key.x, key.y}; return true; }
        return false;
    };

    std::ifstream table(argv[2]);
    std::string row;
    std::mt19937 random(7);
    std::normal_distribution<double> offset(0, noise * keyWidth);
    size_t tried = 0, first = 0, withinThree = 0, uses = 0, usesFirst = 0, usesWithinThree = 0, longest = 0;
    double seconds = 0, slowest = 0;
    std::vector<std::string> misses;
    while (tried < wanted && std::getline(table, row)) {
        size_t tab = row.find('\t');
        std::string word = row.substr(0, tab);
        size_t count = size_t(atoll(row.c_str() + tab + 1));
        Text text = allLowercase(decodeUtf8(word));
        if (text.size() < 2 || dictionary->frequency(word) == 0 || encodeUtf8(text) != word) continue;
        std::vector<SwipePoint> turns;
        bool hasKeys = true;
        for (CodePoint character : text) {
            SwipePoint centre;
            if (!centreOf(character, centre)) { hasKeys = false; break; }
            if (!turns.empty() && turns.back().x == centre.x && turns.back().y == centre.y) continue;
            turns.push_back(centre);
        }
        if (!hasKeys || turns.size() < 2) continue;
        for (SwipePoint &turn : turns) { turn.x += offset(random); turn.y += offset(random); }
        // Each corner is rounded within a third of a key of its turning point, as a finger rounds it without
        // stopping; the two ends stay.
        std::vector<SwipePoint> rounded{turns.front()};
        for (size_t i = 1; i + 1 < turns.size(); i++) {
            auto towards = [&](const SwipePoint &other) {
                double span = std::hypot(other.x - turns[i].x, other.y - turns[i].y);
                double share = span > 0 ? std::min(keyWidth / 3, span / 2) / span : 0;
                return SwipePoint{turns[i].x + (other.x - turns[i].x) * share, turns[i].y + (other.y - turns[i].y) * share};
            };
            SwipePoint in = towards(turns[i - 1]), out = towards(turns[i + 1]);
            rounded.push_back(in);
            rounded.push_back({in.x * 0.25 + turns[i].x * 0.5 + out.x * 0.25, in.y * 0.25 + turns[i].y * 0.5 + out.y * 0.25});
            rounded.push_back(out);
        }
        rounded.push_back(turns.back());
        turns = rounded;
        std::vector<SwipePoint> path;
        for (size_t i = 0; i + 1 < turns.size(); i++) {
            double span = std::hypot(turns[i + 1].x - turns[i].x, turns[i + 1].y - turns[i].y);
            size_t steps = std::max<size_t>(1, size_t(span / (keyWidth / 6)));
            for (size_t step = 0; step < steps; step++) {
                double share = double(step) / double(steps);
                path.push_back({turns[i].x + (turns[i + 1].x - turns[i].x) * share, turns[i].y + (turns[i + 1].y - turns[i].y) * share});
            }
        }
        path.push_back(turns.back());

        auto started = std::chrono::steady_clock::now();
        std::vector<std::string> read = dictionary->swipe(keys, path, 3);
        double took = std::chrono::duration<double>(std::chrono::steady_clock::now() - started).count();
        seconds += took;
        slowest = std::max(slowest, took);
        tried++;
        uses += count;
        longest = std::max(longest, text.size());
        size_t rank = 0;
        for (size_t i = 0; i < read.size(); i++) if (read[i] == word) { rank = i + 1; break; }
        if (rank == 1) { first++; usesFirst += count; }
        if (rank >= 1) { withinThree++; usesWithinThree += count; }
        if (rank != 1 && misses.size() < 25) misses.push_back(word + "→" + (read.empty() ? std::string("nothing") : read[0]));
    }
    printf("%zu words (longest %zu letters), noise %.2f: first %.1f%%, within three %.1f%%; by use: first %.1f%%, within three %.1f%%\n",
           tried, longest, noise, 100.0 * double(first) / double(tried), 100.0 * double(withinThree) / double(tried),
           100.0 * double(usesFirst) / double(uses), 100.0 * double(usesWithinThree) / double(uses));
    printf("time per word: mean %.1f ms, slowest %.1f ms\n", 1000 * seconds / double(tried), 1000 * slowest);
    printf("first misses:");
    for (const std::string &miss : misses) printf(" %s", miss.c_str());
    printf("\n");
    return 0;
}
