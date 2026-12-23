#pragma once
#include "unsupported_dictionary.h"
#include <cstddef>
#include <string>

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

}
