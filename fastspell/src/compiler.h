#pragma once
#include "unsupported_dictionary.h"
#include <cstddef>
#include <string>
#include <vector>

namespace fastspell {

struct CompileReport {
    size_t wordCount;
    // Words of the counted text that the dictionary accepts.
    size_t usedWordCount;
    size_t edgeCount;
    size_t fileBytes;
};

// Turns a Hunspell .aff and .dic pair into one compiled dictionary file.
// Throws UnsupportedDictionary when the pair uses a feature this version does not implement.
// `countsPath`, when not empty, names a table of word, tab, count from a body of text (tool/corpus/count_words.py);
// the words of it that the dictionary accepts are stored with a level of use, for ranking and for swipe typing.
CompileReport compileDictionary(const std::string &affixPath, const std::string &dictionaryPath, const std::string &outputPath,
                                const std::string &countsPath = "");

struct DictionaryFiles {
    std::string affixPath;
    std::string dictionaryPath;
};

// One compiled dictionary of several pairs: a word any of them accepts is accepted, and their ignored
// characters, neighbouring keys and replacement rules are put together. A word one of them forbids stays
// forbidden only if no other accepts it.
CompileReport compileDictionaries(const std::vector<DictionaryFiles> &sources, const std::string &outputPath,
                                  const std::string &countsPath = "");

}
