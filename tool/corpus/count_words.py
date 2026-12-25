#!/usr/bin/env python3
"""Counts the Armenian words of a Wikimedia pages-articles dump.

Usage: python3 count_words.py <dump.xml.bz2> <words.tsv to write> [reformed | classical]

Reads the articles of the main namespace (redirects left out), strips the wiki markup and writes one row per
word that occurs at least twice: word, count, most frequent first. A word is a run of Armenian letters; the
question, stress and exclamation marks written inside a word are dropped, «և» is counted as the text's
orthography writes it (reformed, the default: «եւ» as «և»; classical: «և» as «եւ»), and capitals are kept as
written (a later step decides which capitalised forms are names).

Three things keep a wiki's habits out of the counts. Section headings are left out («Ծանոթագրություններ» heads
nearly every article). A word counts at most three times per article, so thousands of generated articles of
one pattern cannot lift their few words to the top. And what is written onto a number or an abbreviation is
left out: the ending of «1990-ին», «5-րդ» or «ԱՄՆ-ի», and the abbreviation of «1990 թ.» or «5 կմ.».
A single letter is left out as well (a unit, an initial, an ending after a quoted name), unless it is one of the
words written with one letter: «է», «և», «ի».
"""
import bz2
import html
import re
import sys
from collections import Counter
from enum import Enum


class Orthography(Enum):
    REFORMED = "reformed"
    CLASSICAL = "classical"

    def written(self, word):
        """
        >>> [Orthography.REFORMED.written(word) for word in ("նաեւ", "և", "Եւրոպա", "բառ")]
        ['նաև', 'և', 'Եւրոպա', 'բառ']
        >>> [Orthography.CLASSICAL.written(word) for word in ("նաև", "եւ", "իւր", "բառ")]
        ['նաեւ', 'եւ', 'իւր', 'բառ']
        """
        if self is Orthography.REFORMED:
            return word.replace("եւ", "և")
        return word.replace("և", "եւ")


ARMENIAN_WORD = re.compile(r"[Ա-Ֆա-և]+(?:[՛՜՞][Ա-Ֆա-և]+)*[՛՜՞]?")
MARKS_INSIDE_WORDS = str.maketrans("", "", "՛՜՞")
NESTING = re.compile(r"\{\{|\}\}|\{\||\|\}")
COMMENT = re.compile(r"<!--.*?-->", re.S)
REFERENCE = re.compile(r"<ref[^>/]*/>|<ref[^>]*>.*?</ref>", re.S | re.I)
HIDDEN_BLOCK = re.compile(r"<(gallery|math|source|syntaxhighlight|timeline|score|nowiki|pre)[^>]*>.*?</\1>", re.S | re.I)
TAG = re.compile(r"</?[a-zA-Z][^>]*>")
FILE_OR_CATEGORY_LINK = re.compile(r"\[\[[^\[\]|:]{2,20}:[^\[\]]*(?:\[\[[^\[\]]*\]\][^\[\]]*)*\]\]")
PIPED_LINK = re.compile(r"\[\[[^\[\]|]*\|([^\[\]]*)\]\]")
PLAIN_LINK = re.compile(r"\[\[([^\[\]|]*)\]\]")
EXTERNAL_LINK = re.compile(r"\[https?://\S+\s*([^\]]*)\]")
URL = re.compile(r"https?://\S+")
HEADING = re.compile(r"^=+[^=\n]*=+[ \t]*$", re.M)
# An ending follows a hyphen that follows a digit, a Latin letter or an Armenian capital.
ENDING_BEFORE = re.compile(r"(?:[0-9]|[0-9A-Za-z\u0531-\u0556][-\u2010\u2011\u2013\u058A])$")
ABBREVIATION_BEFORE = re.compile(r"[0-9]\s?$")
USES_COUNTED_PER_ARTICLE = 3
WORDS_OF_ONE_LETTER = {"է", "և", "ի", "Է", "Ի"}


def without_templates_and_tables(text):
    kept, depth, position = [], 0, 0
    for match in NESTING.finditer(text):
        if depth == 0:
            kept.append(text[position:match.start()])
        depth = depth + 1 if match.group() in ("{{", "{|") else max(0, depth - 1)
        position = match.end()
    if depth == 0:
        kept.append(text[position:])
    return " ".join(kept)


def plain_text(wikitext):
    text = html.unescape(wikitext)
    text = COMMENT.sub(" ", text)
    text = REFERENCE.sub(" ", text)
    text = HIDDEN_BLOCK.sub(" ", text)
    text = without_templates_and_tables(text)
    text = HEADING.sub(" ", text)
    text = TAG.sub(" ", text)
    text = FILE_OR_CATEGORY_LINK.sub(" ", text)
    text = PIPED_LINK.sub(r"\1", text)
    text = PLAIN_LINK.sub(r"\1", text)
    text = EXTERNAL_LINK.sub(r"\1", text)
    return URL.sub(" ", text)


def articles(dump_path):
    """Yields the wikitext of each main-namespace page that is not a redirect."""
    with bz2.open(dump_path, "rt", encoding="utf-8") as dump:
        namespace, is_redirect, lines = None, False, None
        for line in dump:
            if lines is not None:
                end = line.find("</text>")
                if end < 0:
                    lines.append(line)
                    continue
                lines.append(line[:end])
                if namespace == "0" and not is_redirect:
                    yield "".join(lines)
                lines = None
            elif "<page>" in line:
                namespace, is_redirect = None, False
            elif "<ns>" in line:
                namespace = line.strip()[4:-5]
            elif "<redirect" in line:
                is_redirect = True
            elif "<text" in line:
                start = line.find(">", line.find("<text")) + 1
                if line.rstrip().endswith("/>"):
                    continue
                end = line.find("</text>")
                if end >= 0:
                    if namespace == "0" and not is_redirect:
                        yield line[start:end]
                else:
                    lines = [line[start:]]


def main():
    dump_path, output_path = sys.argv[1], sys.argv[2]
    orthography = Orthography(sys.argv[3]) if len(sys.argv) > 3 else Orthography.REFORMED
    counts, article_count, word_count = Counter(), 0, 0
    for wikitext in articles(dump_path):
        article_count += 1
        text = plain_text(wikitext)
        uses_in_article = Counter()
        for match in ARMENIAN_WORD.finditer(text):
            before = text[max(0, match.start() - 3):match.start()]
            is_abbreviation = len(match.group()) <= 2 and text[match.end():match.end() + 1] == "."
            if ENDING_BEFORE.search(before) or (is_abbreviation and ABBREVIATION_BEFORE.search(before)):
                continue
            word = orthography.written(match.group().translate(MARKS_INSIDE_WORDS))
            if len(word) == 1 and word not in WORDS_OF_ONE_LETTER:
                continue
            word_count += 1
            if uses_in_article[word] < USES_COUNTED_PER_ARTICLE:
                uses_in_article[word] += 1
                counts[word] += 1
        if article_count % 20000 == 0:
            print(f"{article_count} articles, {word_count} words, {len(counts)} distinct", file=sys.stderr, flush=True)
    with open(output_path, "w", encoding="utf-8") as output:
        for word, count in counts.most_common():
            if count < 2:
                break
            output.write(f"{word}\t{count}\n")
    print(f"done: {article_count} articles, {word_count} words, {len(counts)} distinct", file=sys.stderr)


if __name__ == "__main__":
    main()
