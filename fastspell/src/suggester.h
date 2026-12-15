#pragma once
#include <string>
#include <string_view>
#include <vector>

namespace fastspell {

class CompiledDictionary;

std::vector<std::string> suggestWords(const CompiledDictionary &dictionary, std::string_view word, size_t limit);

}
