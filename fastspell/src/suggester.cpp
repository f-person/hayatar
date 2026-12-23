#include "suggester.h"
#include "compiled_dictionary.h"
#include <algorithm>
#include <unordered_map>

namespace fastspell {

namespace {

// Costs are in tenths of an edit, so that likelier slips can be cheaper than a full edit.
constexpr int editCost = 10;
constexpr int neighbouringKeyCost = 7;
constexpr int swapCost = 8;
constexpr int replacementRuleCost = 4;
constexpr int splitCost = 12;
constexpr int completionBaseCost = 3;
constexpr int completionCostPerCharacter = 2;
constexpr int inflectedCompletionPenalty = 6;
constexpr int maximumEdits = 2;
constexpr size_t maximumQueryLength = 48;
constexpr size_t maximumCompletionExtension = 8;
constexpr size_t symbolCount = 256;

class Suggester {
public:
    Suggester(const CompiledDictionary &dictionary, size_t limit) : dictionary(dictionary), limit(limit) {}

    std::vector<std::string> run(std::string_view input) {
        Text cleanedInput = dictionary.cleanedForLookup(decodeUtf8(input)).word;
        if (cleanedInput.empty() || cleanedInput.size() > maximumQueryLength || limit == 0) return {};
        Capitalisation capitalisation = capitalisationOf(cleanedInput);
        query = allLowercase(cleanedInput);

        prepareSubstitutionCosts();
        addReplacementRuleCandidates();
        addCompletions();
        searchWithin(editCost);
        for (int edits = 2; edits <= maximumEdits && costByWord.size() < limit * 2; edits++) searchWithin(edits * editCost);
        if (costByWord.size() < limit) addSplits();

        std::vector<std::pair<Text, int>> ranked(costByWord.begin(), costByWord.end());
        auto lengthGap = [&](const Text &word) { return word.size() > query.size() ? word.size() - query.size() : query.size() - word.size(); };
        std::sort(ranked.begin(), ranked.end(), [&](const auto &a, const auto &b) {
            if (a.second != b.second) return a.second < b.second;
            // Among equally close words the one more used comes first (no difference without counts).
            unsigned useOfA = dictionary.frequencyLevel(a.first), useOfB = dictionary.frequencyLevel(b.first);
            if (useOfA != useOfB) return useOfA > useOfB;
            return lengthGap(a.first) != lengthGap(b.first) ? lengthGap(a.first) < lengthGap(b.first) : a.first < b.first;
        });

        std::vector<std::string> suggestions;
        for (auto &[word, cost] : ranked) {
            if (suggestions.size() == limit) break;
            Text shown = word;
            if (capitalisation == Capitalisation::all) for (CodePoint &c : shown) c = uppercased(c);
            else if (capitalisation == Capitalisation::initial) shown = withCapitalAt(shown, 0);
            if (shown == cleanedInput) continue;
            std::string encoded = encodeUtf8(shown);
            if (std::find(suggestions.begin(), suggestions.end(), encoded) == suggestions.end()) suggestions.push_back(encoded);
        }
        return suggestions;
    }

private:
    const CompiledDictionary &dictionary;
    size_t limit;
    Text query;
    std::unordered_map<Text, int> costByWord;
    // substitutionCosts[position * symbolCount + symbol]: the cost of reading that symbol where the query has its character.
    std::vector<uint8_t> substitutionCosts;
    std::vector<CodePoint> lowercasedCharacters;

    void add(const Text &word, int cost) {
        auto [found, isNew] = costByWord.emplace(word, cost);
        if (!isNew) found->second = std::min(found->second, cost);
    }

    void prepareSubstitutionCosts() {
        lowercasedCharacters.assign(symbolCount, 0);
        substitutionCosts.assign(query.size() * symbolCount, uint8_t(editCost));
        for (size_t index = 0; index < dictionary.alphabetSize(); index++) {
            uint8_t symbol = symbolAt(index);
            CodePoint character = lowercased(dictionary.characterOf(symbol));
            lowercasedCharacters[symbol] = character;
            for (size_t position = 0; position < query.size(); position++) {
                uint8_t &cost = substitutionCosts[position * symbolCount + symbol];
                if (character == query[position]) cost = 0;
                else if (dictionary.areNeighbouringKeys(query[position], character)) cost = uint8_t(neighbouringKeyCost);
            }
        }
    }

    // One walk over the word graph that keeps a row of edit distances per node and abandons a branch
    // as soon as no cell of its row is within the budget.
    void searchWithin(int budget) {
        size_t width = query.size() + 1;
        size_t deepestNode = query.size() + size_t(budget / editCost);
        std::vector<int> distanceRows((deepestNode + 2) * width);
        for (size_t j = 0; j < width; j++) distanceRows[j] = int(j) * editCost;
        Text path;
        search(dictionary.acceptedRoot(), 0, deepestNode, budget, distanceRows, path);
    }

    void search(uint32_t node, size_t depth, size_t deepestNode, int budget, std::vector<int> &distanceRows, Text &path) {
        if (depth > deepestNode) return;
        size_t length = query.size();
        size_t width = length + 1;
        const int *previous = &distanceRows[depth * width];
        int *current = &distanceRows[(depth + 1) * width];
        dictionary.forEachEdge(node, [&](const Edge &edge) {
            uint8_t symbol = edge.symbol();
            CodePoint character = lowercasedCharacters[symbol];
            current[0] = previous[0] + editCost;
            int best = current[0];
            for (size_t j = 1; j <= length; j++) {
                int value = std::min({previous[j - 1] + substitutionCosts[(j - 1) * symbolCount + symbol], previous[j] + editCost, current[j - 1] + editCost});
                if (depth > 0 && j > 1 && character == query[j - 2] && lowercased(path[depth - 1]) == query[j - 1]) {
                    value = std::min(value, distanceRows[(depth - 1) * width + j - 2] + swapCost);
                }
                current[j] = value;
                best = std::min(best, value);
            }
            path.push_back(dictionary.characterOf(symbol));
            if (edge.endsWord() && current[length] <= budget) add(path, current[length]);
            if (best <= budget) search(edge.target(), depth + 1, deepestNode, budget, distanceRows, path);
            path.pop_back();
            return true;
        });
    }

    void addReplacementRuleCandidates() {
        for (const ReplacementRule &rule : dictionary.replacements()) {
            for (size_t at = query.find(rule.pattern); at != Text::npos; at = query.find(rule.pattern, at + 1)) {
                if (rule.anchorsStart && at != 0) continue;
                if (rule.anchorsEnd && at + rule.pattern.size() != query.size()) continue;
                Text candidate = query.substr(0, at) + rule.replacement + query.substr(at + rule.pattern.size());
                if (isValidPhrase(candidate)) add(candidate, replacementRuleCost);
            }
        }
    }

    bool isValidPhrase(const Text &phrase) const {
        size_t start = 0;
        while (true) {
            size_t space = phrase.find(U' ', start);
            Text word = phrase.substr(start, space == Text::npos ? Text::npos : space - start);
            if (!dictionary.contains(dictionary.acceptedRoot(), word)) return false;
            if (space == Text::npos) return true;
            start = space + 1;
        }
    }

    void addSplits() {
        for (size_t at = 2; at + 2 <= query.size(); at++) {
            Text phrase = query.substr(0, at) + U' ' + query.substr(at);
            if (isValidPhrase(phrase)) add(phrase, splitCost);
        }
    }

    // Words that continue the typed text, shortest first; whole dictionary entries before inflected forms.
    void addCompletions() {
        size_t completionCount = 0;
        for (uint32_t root : {dictionary.stemRoot(), dictionary.acceptedRoot()}) {
            int penalty = root == dictionary.stemRoot() ? 0 : inflectedCompletionPenalty;
            for (bool startsWithCapital : {false, true}) {
                Text prefix = startsWithCapital ? withCapitalAt(query, 0) : query;
                if (startsWithCapital && prefix == query) continue;
                bool exists;
                uint32_t node = dictionary.nodeAfter(root, prefix, exists);
                for (size_t extension = 1; extension <= maximumCompletionExtension && completionCount < limit * 2; extension++) {
                    Text path = prefix;
                    collectAtDepth(node, extension, path, completionBaseCost + penalty + completionCostPerCharacter * int(extension), completionCount);
                }
            }
        }
    }

    void collectAtDepth(uint32_t node, size_t remaining, Text &path, int cost, size_t &completionCount) {
        dictionary.forEachEdge(node, [&](const Edge &edge) {
            path.push_back(dictionary.characterOf(edge.symbol()));
            if (remaining > 1) {
                collectAtDepth(edge.target(), remaining - 1, path, cost, completionCount);
            } else if (edge.endsWord()) {
                add(path, cost);
                completionCount++;
            }
            path.pop_back();
            return completionCount < limit * 2;
        });
    }
};

}

std::vector<std::string> suggestWords(const CompiledDictionary &dictionary, std::string_view word, size_t limit) {
    return Suggester(dictionary, limit).run(word);
}

}
