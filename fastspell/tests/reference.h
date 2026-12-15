#pragma once
// The Hunspell the tests compare against: upstream by default, or the copy the app ships when built
// with -DREFERENCE_IS_SHIPPED_COPY.
#ifdef REFERENCE_IS_SHIPPED_COPY
#include "hunspell.h"
#else
#include "hunspell.hxx"
#endif
#include <string>
#include <vector>

class ReferenceChecker {
public:
    ReferenceChecker(const char *affixPath, const char *dictionaryPath) : hunspell(affixPath, dictionaryPath) {}

#ifdef REFERENCE_IS_SHIPPED_COPY
    static constexpr const char *name = "shipped";
    bool spell(const std::string &word) { return hunspell.spell(word.c_str()) != 0; }
    std::vector<std::string> suggest(const std::string &word) {
        char **list = NULL;
        int count = hunspell.suggest(&list, word.c_str());
        std::vector<std::string> suggestions(list, list + (count > 0 ? count : 0));
        hunspell.free_list(&list, count);
        return suggestions;
    }
#else
    static constexpr const char *name = "upstream";
    bool spell(const std::string &word) { return hunspell.spell(word); }
    std::vector<std::string> suggest(const std::string &word) { return hunspell.suggest(word); }
#endif

private:
    Hunspell hunspell;
};
