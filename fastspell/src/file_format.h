#pragma once
#include <cstddef>
#include <cstdint>

namespace fastspell {

// A compiled dictionary is one little-endian file of 32-bit units, read in place from a memory map.
//
// Each distinct character of the dictionary is a symbol: its 1-based position in the sorted alphabet.
// The word graphs are minimal acyclic automata over symbols. A node is a run of edges ending with the
// edge flagged `isLast`; node 0 has no edges.
constexpr size_t maximumAlphabetSize = 254;

inline uint8_t symbolAt(size_t alphabetIndex) { return uint8_t(alphabetIndex + 1); }
inline size_t alphabetIndexOf(uint8_t symbol) { return size_t(symbol) - 1; }

struct Edge {
    uint32_t bits;

    static constexpr uint32_t maximumTarget = (1u << 22) - 1;
    static Edge make(uint8_t symbol, bool endsWord, bool isLast, uint32_t target) {
        return Edge{uint32_t(symbol) | (endsWord ? 1u << 8 : 0) | (isLast ? 1u << 9 : 0) | (target << 10)};
    }
    uint8_t symbol() const { return bits & 0xFF; }
    bool endsWord() const { return bits & (1u << 8); }
    bool isLast() const { return bits & (1u << 9); }
    uint32_t target() const { return bits >> 10; }
};

struct Section {
    uint32_t offset;
    uint32_t count;
};

enum ReplacementAnchor : uint32_t { anchorsStart = 1, anchorsEnd = 2 };

// A replacement rule is stored as these three units followed by the pattern and then the replacement.
struct ReplacementRecordHeader {
    uint32_t anchors;
    uint32_t patternLength;
    uint32_t replacementLength;
};

struct FileHeader {
    static constexpr uint32_t expectedMagic = 0x4C505346;
    static constexpr uint32_t currentVersion = 4;

    uint32_t magic;
    uint32_t version;
    uint32_t wordCount;
    uint32_t rootNode;
    uint32_t allCapitalsOnlyRootNode;
    uint32_t forbiddenRootNode;
    uint32_t stemRootNode;
    Section edges;
    Section alphabet;
    Section ignoredCharacters;
    // Pairs of characters whose keys are neighbours.
    Section neighbouringKeys;
    Section replacements;
    // The words of the text the dictionary was compiled with, by how much that text uses them: the root of
    // one graph per level, the rarest first. Empty when it was compiled without counts.
    Section frequencyLevelRoots;
    // All the words of those graphs in one graph.
    uint32_t usedWordsRootNode;
};

constexpr size_t frequencyLevelCount = 15;

}
