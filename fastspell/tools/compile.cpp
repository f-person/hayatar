// fastspell-compile <aff> <dic> <output> [<counts.tsv>]
#include "../src/compiler.h"
#include <cstdio>
#include <exception>

int main(int argc, char **argv) {
    if (argc != 4 && argc != 5) { fprintf(stderr, "usage: fastspell-compile <aff> <dic> <output> [<counts.tsv>]\n"); return 2; }
    try {
        fastspell::CompileReport report = fastspell::compileDictionary(argv[1], argv[2], argv[3], argc == 5 ? argv[4] : "");
        printf("words=%zu used=%zu edges=%zu bytes=%zu\n", report.wordCount, report.usedWordCount, report.edgeCount, report.fileBytes);
    } catch (const std::exception &error) {
        fprintf(stderr, "error: %s\n", error.what());
        return 1;
    }
    return 0;
}
