#pragma once
#include "dictionary_source.h"
#include <string>
#include <string_view>
#include <vector>

namespace fastspell {

// UTF-8 words in one buffer, sorted by code point and unique.
class WordList {
public:
    void add(const Text &word);
    // Leaves the list unsorted until `sortAndDeduplicate`.
    void addAll(const WordList &other);
    void sortAndDeduplicate();
    size_t size() const { return starts.size(); }
    std::string_view operator[](size_t index) const { return std::string_view(bytes.data() + starts[index]); }
    bool contains(std::string_view word) const;

private:
    std::string bytes;
    std::vector<uint64_t> starts;
};

struct WordForms {
    // Every word Hunspell's affix rules accept, as written in the dictionary (case kept, ignored characters removed).
    WordList accepted;
    // Forms of the capitalised twins Hunspell adds for mixed-case and flagged all-capitals entries;
    // they are valid only for words typed entirely in capitals.
    WordList acceptedInAllCapitalsOnly;
    // Forbidden entries and everything derived from them. Meeting one while trying the capitalised
    // spelling of a word makes Hunspell reject the word outright.
    WordList forbidden;
    // Dictionary entries usable on their own; suggestions prefer them when completing a prefix.
    WordList stems;
};

WordForms expandWordForms(const DictionarySource &source);

}
