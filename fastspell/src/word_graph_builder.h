#pragma once
#include "file_format.h"
#include <string_view>
#include <vector>

namespace fastspell {

// Builds minimal word graphs from sorted, unique symbol strings (Daciuk's incremental algorithm):
// nodes that accept the same set of endings are stored once. Several graphs can share one edge array.
class WordGraphBuilder {
public:
    WordGraphBuilder();
    void add(std::string_view symbols);
    // Ends the current graph and returns its root node; the next `add` starts another graph.
    uint32_t finishGraph();
    const std::vector<Edge> &edges() const { return storedEdges; }

private:
    struct PendingEdge {
        uint8_t symbol;
        bool endsWord;
        uint32_t target;
    };

    std::vector<Edge> storedEdges;
    // An open-addressing hash set of stored nodes; 0 marks an empty slot.
    std::vector<uint32_t> registerSlots;
    size_t registeredCount = 0;
    // The nodes along the previous word, which later words may still extend.
    std::vector<std::vector<PendingEdge>> pendingNodes;
    std::string previous;

    void minimiseDownTo(size_t depth);
    uint32_t store(const std::vector<PendingEdge> &node);
    void growRegister();
    size_t slotFor(uint32_t node, size_t hash) const;
    size_t hashOf(uint32_t node) const;
    bool nodesEqual(uint32_t a, uint32_t b) const;
};

}
