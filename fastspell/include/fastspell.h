// C interface of fastspell, for Swift and Objective-C callers. All text is UTF-8; no argument may be NULL.
#ifndef FASTSPELL_H
#define FASTSPELL_H

#include <stdbool.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct fastspell_dictionary fastspell_dictionary;

// Opens a dictionary compiled by fastspell-compile. Returns NULL if the file is missing or not a dictionary.
fastspell_dictionary *fastspell_open(const char *path);
void fastspell_close(fastspell_dictionary *dictionary);

bool fastspell_spell(const fastspell_dictionary *dictionary, const char *word);

// Calls `receive` for up to `limit` suggestions, best first.
typedef void (*fastspell_receiver)(const char *suggestion, void *context);
void fastspell_suggest(const fastspell_dictionary *dictionary, const char *word, size_t limit, fastspell_receiver receive, void *context);

// How much a word is used in the text the dictionary was compiled with: 0 for a word that text never used,
// then 1 (rare) to 15 (among the most used). 0 for every word when the dictionary was compiled without counts.
unsigned fastspell_frequency(const fastspell_dictionary *dictionary, const char *word);

// A letter key of the keyboard a swipe was drawn on: the text it types (one lowercase letter) and its centre.
typedef struct {
    const char *character;
    double x;
    double y;
} fastspell_key;

// Where the finger was, in the unit of the keys' centres, and when, in seconds.
typedef struct {
    double x;
    double y;
    double time;
} fastspell_point;

// Reads a finger's path over the keys as a word (swipe typing) and calls `receive` for up to `limit` words (at most
// 32) it may spell, best first, in lowercase unless the dictionary only knows the word with capitals. Needs a
// dictionary compiled with counts; without them, or for a path that spells nothing, it calls nothing. Points and
// keys with a coordinate that is not a finite number are left out, and the search for words stops after a fixed
// amount of work, whatever the path and keys.
void fastspell_swipe(const fastspell_dictionary *dictionary, const fastspell_key *keys, size_t key_count,
                     const fastspell_point *path, size_t point_count, size_t limit,
                     fastspell_receiver receive, void *context);

#ifdef __cplusplus
}
#endif

#endif
