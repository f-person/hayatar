# fastspell

A spell checker and suggester that reads Hunspell dictionaries and answers much faster than Hunspell,
for the Armenian keyboard. It accepts exactly the words upstream Hunspell 1.7.6 accepts for the three
bundled dictionaries; suggestions are produced by a different method and are not the same lists.

## How it works

1. **Compile, offline.** `fastspell-compile` parses a `.aff`/`.dic` pair, generates every word form
   the affix rules allow, and stores the forms in a minimal word graph: a structure where words share
   their common beginnings and endings. The 17.9 million forms of Hyspell fit in under 1 MB.
2. **Open.** The runtime maps the file into memory and checks it once. Nothing is parsed, and the
   graph does not count against the process's memory footprint.
3. **Spell.** One walk through the graph, plus Hunspell's rules for capital letters, trailing dots,
   numbers and hyphens.
4. **Suggest.** One bounded walk of the same graph for words within one or two edits (a neighbouring
   key and a swapped pair cost less than a full edit), the dictionary's `REP` rules, completions of
   the typed prefix, and a split into two words.

## Use

```sh
bash fastspell/build.sh                      # prints the output folder
<out>/fastspell-compile x.aff x.dic x.fspl
```

```c
#include "fastspell.h"
fastspell_dictionary *dictionary = fastspell_open(path);   // NULL if the file is not a valid dictionary
bool isCorrect = fastspell_spell(dictionary, "բառարան");
fastspell_suggest(dictionary, "բառավան", 15, receive, context);
fastspell_close(dictionary);
```

A dictionary can be used from several threads at once. The rewritten keyboard (`HayatarKeyboard`) links it as a local Swift package.

## Tests

`bash fastspell/tests/run.sh` (macOS; about 30 minutes, `QUICK=1` for the benchmarks only):

| Test | What fails it |
|---|---|
| `differential` against upstream Hunspell | any word the two judge differently, out of about 12 million per dictionary |
| `differential` against the copy the app ships | a disagreement not explained by that copy's missing case table or older hyphen rules |
| `quality` | fastspell offering the intended word less often than the reference |
| `suggestions` | fixed expectations for suggestions, and for rejecting damaged files |
| sanitized pass | undefined behaviour or a bad memory access in fastspell's own code |

`benchmark` prints load time, memory and spell-check speed. The upstream sources are expected at
`../hunspell` next to this repository; set `HUNSPELL_SOURCE` to its `src/hunspell` folder otherwise.

## Which parts of Hunspell are covered

The compiler stops with an error on any directive outside the first two groups.

| Group | Directives | State |
|---|---|---|
| Used by the Armenian dictionaries | `SET UTF-8`, `FLAG` (all four types), `PFX`, `SFX` with conditions, stripping, cross product and continuation classes (two suffixes; a prefix with one or two suffixes), `NEEDAFFIX`, `FORBIDDENWORD`, `IGNORE`, `REP`, `KEY`; in `.dic`: flags, escaped slashes, homonyms, morphological fields skipped | Implemented |
| Read and not needed | `LANG`, `WORDCHARS`, `TRY` (the edit search tries every letter of the dictionary) | Accepted |
| Word rules without a directive | capitalisation (lowercase, initial, all capitals, mixed), the hidden capitalised twins of mixed-case entries, trailing dots, numbers, the default `BREAK` table for hyphens | Implemented |
| Compounding | `COMPOUNDFLAG`, `COMPOUNDBEGIN/MIDDLE/END`, `COMPOUNDRULE`, `COMPOUNDMIN`, `COMPOUNDWORDMAX`, `COMPOUNDPERMITFLAG`, `COMPOUNDFORBIDFLAG`, `COMPOUNDROOT`, `COMPOUNDMORESUFFIXES`, `ONLYINCOMPOUND`, `CHECKCOMPOUNDDUP/REP/CASE/TRIPLE/PATTERN`, `SIMPLIFIEDTRIPLE`, `FORCEUCASE`, `COMPOUNDSYLLABLE`, `SYLLABLENUM` | Not implemented. Compounds are unbounded, so they cannot be expanded into a fixed set; they need a run-time check over the graph. |
| Other affix options | `COMPLEXPREFIXES`, `CIRCUMFIX`, `FULLSTRIP`, `KEEPCASE`, `CHECKSHARPS`, `AF`, `AM`, custom `BREAK` | Not implemented |
| Conversion | `ICONV`, `OCONV`, encodings other than UTF-8 | Not implemented |
| Suggestion tuning | `MAP`, `PHONE`, `NOSUGGEST`, `MAXNGRAMSUGS`, `MAXDIFF`, `ONLYMAXDIFF`, `MAXCPDSUGS`, `NOSPLITSUGS`, `SUGSWITHDOTS`, `WARN`, `FORBIDWARN`, `SUBSTANDARD`, the `ph:` field | Not implemented |
| Morphology | analysis, stemming, generation, the `st:`, `po:`, `ds:`, `is:` and related fields | Not implemented |

Two limits of this version: a dictionary may hold at most 254 distinct characters, and case mapping
covers Basic Latin, Latin-1, Greek, Cyrillic and Armenian.

## Layout

| File | Holds |
|---|---|
| `include/fastspell.h` | the C interface |
| `src/dictionary_source.*` | the `.aff`/`.dic` parser |
| `src/word_forms.*` | expansion of entries into word forms, following Hunspell's affix checks |
| `src/word_graph_builder.*` | the minimal word graph |
| `src/file_format.h` | the layout of a compiled file, shared by compiler and runtime |
| `src/compiler.*` | writes a compiled file |
| `src/compiled_dictionary.*` | maps and validates a compiled file |
| `src/dictionary.*` | the spelling rules |
| `src/suggester.*` | suggestions |
| `src/c_api.cpp` | the C bridge |
