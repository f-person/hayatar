// fastspell-check <dictionary.fspl>: reads one word per line and prints each line again behind 1 (the
// dictionary accepts the word) or 0 and a tab. Anything after a tab on an input line is carried along.
#include "fastspell.h"
#include <cstdio>
#include <iostream>
#include <string>

int main(int argc, char **argv) {
    if (argc != 2) { fprintf(stderr, "usage: fastspell-check <dictionary.fspl> < words\n"); return 2; }
    fastspell_dictionary *dictionary = fastspell_open(argv[1]);
    if (!dictionary) { fprintf(stderr, "error: %s is not a compiled dictionary\n", argv[1]); return 1; }
    std::ios::sync_with_stdio(false);
    std::string line;
    while (std::getline(std::cin, line)) {
        std::string word = line.substr(0, line.find('\t'));
        std::cout << (fastspell_spell(dictionary, word.c_str()) ? '1' : '0') << '\t' << line << '\n';
    }
    fastspell_close(dictionary);
    return 0;
}
