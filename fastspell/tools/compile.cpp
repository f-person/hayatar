// fastspell-compile <aff> <dic> <output>
#include "../src/compiler.h"
#include <cstdio>
#include <exception>

int main(int argc, char **argv) {
    if (argc != 4) { fprintf(stderr, "usage: fastspell-compile <aff> <dic> <output>\n"); return 2; }
    try {
        fastspell::CompileReport report = fastspell::compileDictionary(argv[1], argv[2], argv[3]);
        printf("words=%zu edges=%zu bytes=%zu\n", report.wordCount, report.edgeCount, report.fileBytes);
    } catch (const std::exception &error) {
        fprintf(stderr, "error: %s\n", error.what());
        return 1;
    }
    return 0;
}
