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

unsigned fastspell_frequency(const fastspell_dictionary *dictionary, const char *word) {
    try {
        return reinterpret_cast<const Dictionary *>(dictionary)->frequency(word);
    } catch (...) {
        return 0;
    }
}

void fastspell_swipe(const fastspell_dictionary *dictionary, const fastspell_key *keys, size_t key_count,
                     const fastspell_point *path, size_t point_count, size_t limit, fastspell_receiver receive, void *context) {
    try {
        std::vector<fastspell::SwipeKey> swipeKeys;
        for (size_t i = 0; i < key_count; i++) {
            fastspell::Text character = fastspell::decodeUtf8(keys[i].character);
            if (character.size() == 1) swipeKeys.push_back({character[0], keys[i].x, keys[i].y});
        }
        std::vector<fastspell::SwipePoint> points;
        for (size_t i = 0; i < point_count; i++) points.push_back({path[i].x, path[i].y});
        for (const std::string &word : reinterpret_cast<const Dictionary *>(dictionary)->swipe(swipeKeys, points, limit)) receive(word.c_str(), context);
    } catch (...) {
    }
}
