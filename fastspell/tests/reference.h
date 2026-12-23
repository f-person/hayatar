#pragma once
// The Hunspell the tests compare against: upstream.
#include "hunspell.hxx"
#include <string>
#include <vector>

class ReferenceChecker {
public:
    ReferenceChecker(const char *affixPath, const char *dictionaryPath) : hunspell(affixPath, dictionaryPath) {}

    static constexpr const char *name = "upstream";
    bool spell(const std::string &word) { return hunspell.spell(word); }
    std::vector<std::string> suggest(const std::string &word) { return hunspell.suggest(word); }

private:
    Hunspell hunspell;
};
