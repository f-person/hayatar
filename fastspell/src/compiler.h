#pragma once
#include "unsupported_dictionary.h"
#include <cstddef>
#include <string>

namespace fastspell {

struct CompileReport {
    size_t wordCount;
    size_t edgeCount;
    size_t fileBytes;
};

// Turns a Hunspell .aff and .dic pair into one compiled dictionary file.
// Throws UnsupportedDictionary when the pair uses a feature this version does not implement.
CompileReport compileDictionary(const std::string &affixPath, const std::string &dictionaryPath, const std::string &outputPath);

}
