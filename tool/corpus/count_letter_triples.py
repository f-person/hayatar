#!/usr/bin/env python3
"""Counts letter triples over counted words, for weighing which letter is likely next.

Usage: python3 count_letter_triples.py <known words.tsv>... > triples.tsv

Each input row is word, count (as report_coverage.sh writes the words a dictionary accepts). Words are
lowercased and wrapped in a start mark «^^» and an end mark «$»; every run of three is counted once per use of
its word. A row of the output is: the two letters before, the letter that follows, count; so the rows that
share their first column give the odds of each next letter. The start of a word is «^^», its second letter
follows «^» and the first.
"""
import sys
from collections import Counter

triples = Counter()
for path in sys.argv[1:]:
    with open(path, encoding="utf-8") as words:
        for row in words:
            word, count = row.rstrip("\n").split("\t")
            marked = "^^" + word.lower() + "$"
            for index in range(len(marked) - 2):
                triples[(marked[index:index + 2], marked[index + 2])] += int(count)
for (before, following), count in sorted(triples.items(), key=lambda item: (item[0][0], -item[1])):
    print(f"{before}\t{following}\t{count}")
