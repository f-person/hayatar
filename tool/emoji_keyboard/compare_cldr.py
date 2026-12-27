#!/usr/bin/env python3
"""Compares the recorded results of iOS's Armenian emoji search with what the same rule gives on CLDR's Armenian
names and keywords (the sources tool/build_emoji_table.pl builds Hayatar's table from).

  compare_cldr.py <annotations-hy.xml> <annotations-derived-hy.xml> <search-results.tsv>

The rule, as found on iOS's own index: words are lowercased; every query word but the last must be a word of a name or
keyword, the last may be the start of one; an emoji is found when every word reaches it. CLDR's «և» is compared as
«եւ», the spelling iOS's index uses. Prints per query: id, query, iOS's count, CLDR's count, found by both, found
by iOS only, found by CLDR only. Skin tones are ignored (an emoji's toned forms count as the plain one).
"""
import re
import sys

TONES = re.compile('[\U0001F3FB-\U0001F3FF]')


def plain(emoji):
    return TONES.sub('', emoji).replace('️', '')


def words_by_emoji(paths):
    found = {}
    for path in paths:
        for match in re.finditer(r'<annotation cp="([^"]+)"(?: type="tts")?>([^<]*)</annotation>', open(path, encoding='utf-8').read()):
            emoji, text = plain(match.group(1)), match.group(2).replace('&amp;', '&')
            words = found.setdefault(emoji, set())
            for word in re.split(r'[|\s]+', text.lower().replace('և', 'եւ')):
                if word:
                    words.add(word)
    return found


def main(annotations, derived, results_path):
    words_of = words_by_emoji([annotations, derived])
    print('id\tquery\tios\tcldr\tboth\tios_only\tcldr_only')
    for line in list(open(results_path, encoding='utf-8'))[1:]:
        identifier, query, _, _, shown = line.rstrip('\n').split('\t')
        shown = [plain(emoji) for emoji in shown.split()]
        words = query.lower().split()
        if not words:
            continue
        cldr = {emoji for emoji, emoji_words in words_of.items()
                if all(word in emoji_words for word in words[:-1]) and any(w.startswith(words[-1]) for w in emoji_words)}
        ios = set(shown)
        print('\t'.join([identifier, query, str(len(ios)), str(len(cldr)), str(len(ios & cldr)),
                         ' '.join(sorted(ios - cldr)), ' '.join(sorted(cldr - ios))]))


if __name__ == '__main__':
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
