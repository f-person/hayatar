#include "swipe.h"
#include "compiled_dictionary.h"
#include <algorithm>
#include <cmath>
#include <limits>
#include <unordered_map>

namespace fastspell {

namespace {

// Lengths below are in key pitches: the distance between two neighbouring keys.
//
// A word fits a path when its letters' keys can be passed in order: the first at the path's start, the last at
// its end, and each stretch between two letters about as long as the straight line between their keys. The
// cost of a fit is the squared distance of each letter's key from the point of the path given to it, plus the
// squared detour of each stretch; a word's score is its best fit less a bonus for how much the word is used.
constexpr double samplesPerPitch = 3;
constexpr size_t maximumSamples = 120;
constexpr double shortestSwipe = 0.5;
constexpr size_t maximumWordLength = 28;
constexpr size_t maximumEdgesWalked = 400000;
constexpr double unreachable = std::numeric_limits<double>::infinity();
constexpr CodePoint armenianYev = 0x587, armenianYech = 0x565, armenianVyun = 0x582, armenianVev = 0x57E;

class SwipeReader {
public:
    const SwipeWeights weights = swipeWeights();
    // A fit this much worse than the best one found is given up; it covers the largest frequency bonus.
    const double costMargin = weights.bonusPerFrequencyLevel * 15 + 1.5;

    SwipeReader(const CompiledDictionary &dictionary, const std::vector<SwipeKey> &keys, const std::vector<SwipePoint> &path)
        : dictionary(dictionary), keys(keys) {
        pitch = pitchOf(keys);
        resample(path);
        keySequencesOfSymbol.resize(256);
        for (size_t index = 0; index < dictionary.alphabetSize(); index++) {
            uint8_t symbol = symbolAt(index);
            CodePoint character = lowercased(dictionary.characterOf(symbol));
            if (int key = keyOf(character); key >= 0) {
                keySequencesOfSymbol[symbol].push_back({key});
            } else if (character == armenianYev) {
                // «և» has no key of its own; it is slid as «եւ» or as it sounds, «եվ».
                for (CodePoint second : {armenianVyun, armenianVev}) {
                    int first = keyOf(armenianYech), other = keyOf(second);
                    if (first >= 0 && other >= 0) keySequencesOfSymbol[symbol].push_back({first, other});
                }
            }
        }
    }

    std::vector<std::string> run(size_t limit) {
        uint32_t root = dictionary.usedWordsRoot();
        if (root == 0 || samples.size() < 2 || length < shortestSwipe || limit == 0) return {};
        std::vector<double> start(samples.size(), unreachable);
        start[0] = 0;
        Text word;
        walk(root, start, -1, word);

        std::vector<std::pair<double, Text>> ranked;
        for (auto &[text, cost] : costOfWord) {
            ranked.push_back({cost - weights.bonusPerFrequencyLevel * dictionary.frequencyLevel(text), text});
        }
        std::sort(ranked.begin(), ranked.end());
        std::vector<std::string> words;
        for (size_t i = 0; i < ranked.size() && words.size() < limit; i++) words.push_back(encodeUtf8(ranked[i].second));
        return words;
    }

private:
    const CompiledDictionary &dictionary;
    const std::vector<SwipeKey> &keys;
    double pitch = 1;
    double length = 0;
    std::vector<SwipePoint> samples;
    // Path length from the first sample to each sample, in pitches.
    std::vector<double> travelled;
    std::vector<std::vector<std::vector<int>>> keySequencesOfSymbol;
    std::unordered_map<Text, double> costOfWord;
    double bestCost = unreachable;
    size_t edgesWalked = 0;

    static double pitchOf(const std::vector<SwipeKey> &keys) {
        std::vector<double> nearest;
        for (const SwipeKey &a : keys) {
            double closest = unreachable;
            for (const SwipeKey &b : keys) {
                double distance = std::hypot(a.x - b.x, a.y - b.y);
                if (distance > 0) closest = std::min(closest, distance);
            }
            if (closest != unreachable) nearest.push_back(closest);
        }
        if (nearest.empty()) return 1;
        std::nth_element(nearest.begin(), nearest.begin() + nearest.size() / 2, nearest.end());
        return nearest[nearest.size() / 2];
    }

    int keyOf(CodePoint character) const {
        for (size_t i = 0; i < keys.size(); i++) if (keys[i].character == character) return int(i);
        return -1;
    }

    // Evenly spaced points along the path, in pitches.
    void resample(const std::vector<SwipePoint> &path) {
        if (path.empty()) return;
        std::vector<double> along(path.size(), 0);
        for (size_t i = 1; i < path.size(); i++) {
            along[i] = along[i - 1] + std::hypot(path[i].x - path[i - 1].x, path[i].y - path[i - 1].y) / pitch;
        }
        length = along.back();
        size_t count = std::min(maximumSamples, std::max<size_t>(2, size_t(length * samplesPerPitch) + 1));
        size_t segment = 1;
        for (size_t i = 0; i < count; i++) {
            double target = length * double(i) / double(count - 1);
            while (segment + 1 < path.size() && along[segment] < target) segment++;
            double span = along[segment] - along[segment - 1];
            double share = span > 0 ? (target - along[segment - 1]) / span : 0;
            const SwipePoint &from = path[segment - 1], &to = path[std::min(segment, path.size() - 1)];
            samples.push_back({(from.x + (to.x - from.x) * share) / pitch, (from.y + (to.y - from.y) * share) / pitch});
            travelled.push_back(target);
        }
    }

    double squaredDistance(size_t sample, int key) const {
        double dx = samples[sample].x - keys[size_t(key)].x / pitch, dy = samples[sample].y - keys[size_t(key)].y / pitch;
        return dx * dx + dy * dy;
    }

    // The cost of each sample being where `key` is passed, after `previousKey` (-1 for the first letter) was
    // passed at each earlier sample at the costs `before`.
    std::vector<double> afterKey(const std::vector<double> &before, int previousKey, int key) const {
        std::vector<double> after(samples.size(), unreachable);
        double straight = previousKey < 0 ? 0
            : std::hypot(keys[size_t(key)].x - keys[size_t(previousKey)].x, keys[size_t(key)].y - keys[size_t(previousKey)].y) / pitch;
        // The first letter is where the finger came down.
        size_t lastAllowed = previousKey < 0 ? 0 : samples.size() - 1;
        for (size_t to = 0; to <= lastAllowed; to++) {
            double anchor = squaredDistance(to, key);
            if (anchor > weights.anchorReach * weights.anchorReach) continue;
            double best = unreachable;
            for (size_t from = 0; from <= to; from++) {
                if (before[from] == unreachable) continue;
                double stretch = travelled[to] - travelled[from];
                double detour = stretch - straight;
                double bend = stretch - std::hypot(samples[to].x - samples[from].x, samples[to].y - samples[from].y);
                best = std::min(best, before[from] + weights.detour * detour * detour + weights.bend * bend * bend);
            }
            if (best != unreachable) after[to] = best + anchor;
        }
        return after;
    }

    void walk(uint32_t node, const std::vector<double> &costs, int previousKey, Text &word) {
        if (word.size() >= maximumWordLength) return;
        dictionary.forEachEdge(node, [&](const Edge &edge) {
            if (++edgesWalked > maximumEdgesWalked) return false;
            for (const std::vector<int> &sequence : keySequencesOfSymbol[edge.symbol()]) {
                std::vector<double> after = costs;
                int last = previousKey;
                for (int key : sequence) {
                    after = afterKey(after, last, key);
                    last = key;
                }
                double cheapest = *std::min_element(after.begin(), after.end());
                if (cheapest == unreachable || cheapest > bestCost + costMargin) continue;
                word.push_back(dictionary.characterOf(edge.symbol()));
                if (edge.endsWord() && after.back() != unreachable) {
                    auto found = costOfWord.find(word);
                    if (found == costOfWord.end() || after.back() < found->second) costOfWord[word] = after.back();
                    bestCost = std::min(bestCost, after.back());
                }
                walk(edge.target(), after, last, word);
                word.pop_back();
            }
            return true;
        });
    }
};

}

SwipeWeights &swipeWeights() {
    static SwipeWeights weights;
    return weights;
}

std::vector<std::string> readSwipe(const CompiledDictionary &dictionary, const std::vector<SwipeKey> &keys,
                                   const std::vector<SwipePoint> &path, size_t limit) {
    return SwipeReader(dictionary, keys, path).run(limit);
}

}
