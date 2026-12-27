#!/usr/bin/env python3
"""Checks recorded emoji search results against a rule run on the search index iOS ships for the language
(CoreEmoji.framework/<language>.lproj: term_index.plist, term → documents; document_index.plist, document → term →
weight; both converted to JSON by `plutil -convert json`). The index names documents by number only, so the check is
that one emoji per document explains every recorded query at once.

  explain_search.py <term_index.json> <document_index.json> <search-results.tsv>

The rule: the query is lowercased and split at spaces; every word but the last must be a term, the last one may be the
start of a term; the results are the documents every word reaches; they are listed by the terms the last word
reaches, in code point order, and within a term by the term's weight in the document, heaviest first, each document
once. Prints per query: id, query, results shown, results the rule gives, whether the two agree in count, and the
terms the last word reached; then the documents that two queries tied to different emoji.
"""
import json
import sys


def main(term_path, document_path, results_path):
    terms = json.load(open(term_path, encoding='utf-8'))
    documents = json.load(open(document_path, encoding='utf-8'))
    emoji_of, conflicts = {}, []
    print('id\tquery\tshown\tby_the_rule\tsame_count\tterms_of_the_last_word')
    for line in list(open(results_path, encoding='utf-8'))[1:]:
        identifier, query, _, _, shown = line.rstrip('\n').split('\t')
        shown = shown.split()
        words = query.lower().split()
        if not words:
            continue
        reached = None
        for word in words[:-1]:
            found = set(terms.get(word, []))
            reached = found if reached is None else reached & found
        last_terms = sorted(term for term in terms if term.startswith(words[-1]))
        ordered = []
        for term in last_terms:
            members = sorted(terms[term], key=lambda document: -documents[str(document)][term]['w'])
            ordered.extend(document for document in members if document not in ordered and (reached is None or document in reached))
        if len(ordered) == len(shown):
            for document, emoji in zip(ordered, shown):
                if emoji_of.setdefault(document, emoji) != emoji:
                    conflicts.append(f'{identifier}: document {document} is {emoji_of[document]} elsewhere, {emoji} here')
        print('\t'.join([identifier, query, str(len(shown)), str(len(ordered)), 'yes' if len(ordered) == len(shown) else 'no',
                         ' '.join(last_terms)[:300]]))
    emoji_seen = {}
    for document, emoji in emoji_of.items():
        if emoji in emoji_seen and emoji_seen[emoji] != document:
            conflicts.append(f'{emoji} is document {emoji_seen[emoji]} and {document}')
        emoji_seen[emoji] = document
    print(f'# documents tied to one emoji: {len(emoji_of)}; conflicts: {len(conflicts)}')
    for conflict in conflicts:
        print('# ' + conflict)
    ligature_terms = [term for term in terms if 'և' in term]
    print(f'# terms holding the ligature և (U+0587): {len(ligature_terms)}; holding եւ: {sum("եւ" in term for term in terms)}')


if __name__ == '__main__':
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
