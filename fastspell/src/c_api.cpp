#include "fastspell.h"
#include "dictionary.h"

using fastspell::Dictionary;

fastspell_dictionary *fastspell_open(const char *path) {
    try {
        return reinterpret_cast<fastspell_dictionary *>(Dictionary::open(path).release());
    } catch (...) {
        return nullptr;
    }
}

void fastspell_close(fastspell_dictionary *dictionary) {
    delete reinterpret_cast<Dictionary *>(dictionary);
}

bool fastspell_spell(const fastspell_dictionary *dictionary, const char *word) {
    try {
        return reinterpret_cast<const Dictionary *>(dictionary)->spell(word);
    } catch (...) {
        return false;
    }
}

void fastspell_suggest(const fastspell_dictionary *dictionary, const char *word, size_t limit, fastspell_receiver receive, void *context) {
    try {
        for (const std::string &suggestion : reinterpret_cast<const Dictionary *>(dictionary)->suggest(word, limit)) receive(suggestion.c_str(), context);
    } catch (...) {
    }
}
