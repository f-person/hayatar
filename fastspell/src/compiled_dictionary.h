#pragma once
#include "file_format.h"
#include "text.h"
#include <memory>
#include <string>
#include <unordered_set>
#include <vector>

namespace fastspell {

struct ReplacementRule {
    Text pattern;
    Text replacement;
    bool anchorsStart;
    bool anchorsEnd;
};

struct CleanedWord {
    Text word;
    bool hadTrailingDots;
};

// A compiled dictionary file mapped into memory and checked once, so that every later read is in bounds.
class CompiledDictionary {
public:
    // Returns nullptr for a missing file and for anything that is not a well-formed dictionary of this version.
    static std::unique_ptr<CompiledDictionary> open(const std::string &path);
    ~CompiledDictionary();
    CompiledDictionary(const CompiledDictionary &) = delete;
    CompiledDictionary &operator=(const CompiledDictionary &) = delete;

    uint32_t acceptedRoot() const { return header->rootNode; }
    uint32_t acceptedInAllCapitalsOnlyRoot() const { return header->allCapitalsOnlyRootNode; }
    uint32_t forbiddenRoot() const { return header->forbiddenRootNode; }
    uint32_t stemRoot() const { return header->stemRootNode; }
    // 0 when the dictionary was compiled without counts.
    uint32_t usedWordsRoot() const { return header->frequencyLevelRoots.count == 0 ? 0 : header->usedWordsRootNode; }
    // 0 for a word the counted text never used, else its level from 1 (rare) to `frequencyLevelCount`.
    unsigned frequencyLevel(const Text &word) const;

    const Edge *edgeFor(uint32_t node, uint8_t symbol) const {
        if (node == 0) return nullptr;
        for (const Edge *edge = edges + node;; edge++) {
            if (edge->symbol() == symbol) return edge;
            if (edge->isLast()) return nullptr;
        }
    }

    template <typename Visit> void forEachEdge(uint32_t node, Visit visit) const {
        if (node == 0) return;
        for (const Edge *edge = edges + node;; edge++) {
            if (!visit(*edge) || edge->isLast()) return;
        }
    }

    bool contains(uint32_t root, const Text &word) const;
    // The node reached after reading `prefix` from `root`, or 0 when no word starts that way.
    uint32_t nodeAfter(uint32_t root, const Text &prefix, bool &exists) const;

    size_t alphabetSize() const { return header->alphabet.count; }
    // 0 for a character no word of the dictionary contains.
    uint8_t symbolOf(CodePoint character) const;
    CodePoint characterOf(uint8_t symbol) const { return alphabet[alphabetIndexOf(symbol)]; }
    bool isIgnored(CodePoint character) const;
    bool areNeighbouringKeys(CodePoint a, CodePoint b) const { return neighbouringKeys.count(keyPair(a, b)) > 0; }
    const std::vector<ReplacementRule> &replacements() const { return replacementRules; }

    // Hunspell's preparation of a word: ignored characters, leading spaces and trailing dots removed.
    CleanedWord cleanedForLookup(const Text &input) const;

private:
    CompiledDictionary() = default;

    const void *mapping = nullptr;
    size_t mappingBytes = 0;
    const FileHeader *header = nullptr;
    const Edge *edges = nullptr;
    const uint32_t *alphabet = nullptr;
    std::unordered_set<uint64_t> neighbouringKeys;
    std::vector<ReplacementRule> replacementRules;

    static uint64_t keyPair(CodePoint a, CodePoint b) { return (uint64_t(a) << 32) | b; }
    const uint32_t *sectionData(Section section) const { return static_cast<const uint32_t *>(mapping) + section.offset; }
    bool validateAndIndex();
};

}
