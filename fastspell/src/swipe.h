#pragma once
#include "text.h"
#include <string>
#include <vector>

namespace fastspell {

class CompiledDictionary;

// A letter key: the lowercase letter it types and its centre.
struct SwipeKey {
    CodePoint character;
    double x;
    double y;
};

struct SwipePoint {
    double x;
    double y;
};

// The weights of the reading, in key pitches (the distance between two neighbouring keys). One place holds
// them so that the quality tool can try others.
struct SwipeWeights {
    // How far from a letter's key the path may be where that letter is read.
    double anchorReach = 1.8;
    // For a stretch between two letters: its length beyond the straight line between their keys, squared.
    double detour = 1;
    // For a stretch between two letters: its length beyond the straight line between its own ends, squared;
    // a bend in it means a letter the word does not have.
    double bend = 4;
    // Taken off a word's cost for each level of its use.
    double bonusPerFrequencyLevel = 0.45;
};
SwipeWeights &swipeWeights();

// The most words one reading gives, whatever its `limit`.
constexpr size_t maximumSwipeWords = 32;

// Reads a finger's path over the keys as a word: up to `limit` used words of the dictionary, best first.
// Empty for a dictionary compiled without counts and for a path shorter than half a key. Points and keys with a
// coordinate that is not a finite number are left out, and the search for words stops after a fixed amount of
// work, whatever the path and keys.
std::vector<std::string> readSwipe(const CompiledDictionary &dictionary, const std::vector<SwipeKey> &keys,
                                   const std::vector<SwipePoint> &path, size_t limit);

}
