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

#ifdef __cplusplus
}
#endif

#endif
