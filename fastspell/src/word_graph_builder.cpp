#include "word_graph_builder.h"
#include "unsupported_dictionary.h"
#include <algorithm>

namespace fastspell {

WordGraphBuilder::WordGraphBuilder() : registerSlots(1 << 16, 0) {
    storedEdges.push_back(Edge{0});
    pendingNodes.emplace_back();
}

void WordGraphBuilder::add(std::string_view symbols) {
    size_t sharedLength = 0;
    while (sharedLength < symbols.size() && sharedLength < previous.size() && symbols[sharedLength] == previous[sharedLength]) sharedLength++;
    minimiseDownTo(sharedLength);
    for (size_t i = sharedLength; i < symbols.size(); i++) {
        pendingNodes[i].push_back(PendingEdge{uint8_t(symbols[i]), i + 1 == symbols.size(), 0});
        pendingNodes.emplace_back();
    }
    previous.assign(symbols);
}

uint32_t WordGraphBuilder::finishGraph() {
    minimiseDownTo(0);
    uint32_t root = store(pendingNodes[0]);
    pendingNodes[0].clear();
    previous.clear();
    return root;
}

void WordGraphBuilder::minimiseDownTo(size_t depth) {
    while (pendingNodes.size() > depth + 1) {
        uint32_t node = store(pendingNodes.back());
        pendingNodes.pop_back();
        pendingNodes.back().back().target = node;
    }
}

// Appends the node to the edge array, then drops it again if an identical node is already stored.
uint32_t WordGraphBuilder::store(const std::vector<PendingEdge> &node) {
    if (node.empty()) return 0;
    uint32_t candidate = uint32_t(storedEdges.size());
    for (size_t i = 0; i < node.size(); i++) {
        if (node[i].target > Edge::maximumTarget) throw UnsupportedDictionary("the word graph is too large for this file format");
        storedEdges.push_back(Edge::make(node[i].symbol, node[i].endsWord, i + 1 == node.size(), node[i].target));
    }
    size_t slot = slotFor(candidate, hashOf(candidate));
    if (registerSlots[slot] != 0) {
        storedEdges.resize(candidate);
        return registerSlots[slot];
    }
    registerSlots[slot] = candidate;
    if (++registeredCount * 2 > registerSlots.size()) growRegister();
    return candidate;
}

// FNV-1a over the node's edges.
size_t WordGraphBuilder::hashOf(uint32_t node) const {
    size_t hash = 14695981039346656037ull;
    for (uint32_t i = node;; i++) {
        hash = (hash ^ storedEdges[i].bits) * 1099511628211ull;
        if (storedEdges[i].isLast()) break;
    }
    return hash;
}

bool WordGraphBuilder::nodesEqual(uint32_t a, uint32_t b) const {
    for (;; a++, b++) {
        if (storedEdges[a].bits != storedEdges[b].bits) return false;
        if (storedEdges[a].isLast()) return true;
    }
}

size_t WordGraphBuilder::slotFor(uint32_t node, size_t hash) const {
    size_t mask = registerSlots.size() - 1;
    size_t slot = hash & mask;
    while (registerSlots[slot] != 0 && !nodesEqual(registerSlots[slot], node)) slot = (slot + 1) & mask;
    return slot;
}

void WordGraphBuilder::growRegister() {
    std::vector<uint32_t> old = std::move(registerSlots);
    registerSlots.assign(old.size() * 2, 0);
    for (uint32_t node : old) {
        if (node != 0) registerSlots[slotFor(node, hashOf(node))] = node;
    }
}

}
