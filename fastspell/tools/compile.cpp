// fastspell-compile <aff> <dic> <output> [<counts.tsv>] [--with <aff> <dic>]...
// Each --with adds another dictionary to the same output: a word any of them accepts is accepted.
#include "../src/compiler.h"
#include <cstdio>
#include <exception>
#include <string>
#include <vector>

int main(int argc, char **argv) {
    std::vector<fastspell::DictionaryFiles> sources;
    std::string counts;
    bool isWellFormed = argc >= 4;
    if (isWellFormed) sources.push_back({argv[1], argv[2]});
    for (int i = 4; isWellFormed && i < argc; i++) {
        if (std::string(argv[i]) == "--with" && i + 2 < argc) { sources.push_back({argv[i + 1], argv[i + 2]}); i += 2; }
        else if (i == 4) counts = argv[i];
        else isWellFormed = false;
    }
    if (!isWellFormed) { fprintf(stderr, "usage: fastspell-compile <aff> <dic> <output> [<counts.tsv>] [--with <aff> <dic>]...\n"); return 2; }
    try {
        fastspell::CompileReport report = fastspell::compileDictionaries(sources, argv[3], counts);
        printf("words=%zu used=%zu edges=%zu bytes=%zu\n", report.wordCount, report.usedWordCount, report.edgeCount, report.fileBytes);
    } catch (const std::exception &error) {
        fprintf(stderr, "error: %s\n", error.what());
        return 1;
    }
    return 0;
}
