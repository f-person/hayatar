// Fixed expectations for suggestions and for rejecting bad files, on the bundled dictionaries.
//   suggestions <compiled default dictionary> <compiled hyw dictionary> <scratch folder>
// Independent of the reference Hunspell; built once per reference only because the build loops over tests.
#include "../src/dictionary.h"
#include <algorithm>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>

using namespace fastspell;

static int failureCount = 0;

static void expect(bool condition, const std::string &what) {
    if (condition) return;
    failureCount++;
    printf("  FAILED: %s\n", what.c_str());
}

static size_t rankOf(const std::vector<std::string> &suggestions, const std::string &word) {
    auto found = std::find(suggestions.begin(), suggestions.end(), word);
    return found == suggestions.end() ? 0 : size_t(found - suggestions.begin()) + 1;
}

static std::string joined(const std::vector<std::string> &words) {
    std::string result;
    for (const std::string &word : words) result += word + " ";
    return result;
}

static std::string writeFile(const std::string &folder, const char *name, const std::string &bytes) {
    std::string path = folder + "/" + name;
    std::ofstream(path, std::ios::binary).write(bytes.data(), std::streamsize(bytes.size()));
    return path;
}

int main(int argc, char **argv) {
    if (argc < 4) { fprintf(stderr, "usage: suggestions <compiled default> <compiled hyw> <scratch folder>\n"); return 2; }
    std::unique_ptr<Dictionary> standard = Dictionary::open(argv[1]);
    std::unique_ptr<Dictionary> western = Dictionary::open(argv[2]);
    if (!standard || !western) { fprintf(stderr, "cannot open the compiled dictionaries\n"); return 1; }
    std::string scratch = argv[3];

    std::vector<std::string> properNoun = western->suggest("հայաստան", 15);
    expect(rankOf(properNoun, "Հայաստան") == 1, "a proper noun typed in lowercase gets its capitalised form first, got: " + joined(properNoun));

    std::vector<std::string> oneWrongLetter = standard->suggest("բառավան", 15);
    expect(rankOf(oneWrongLetter, "բառարան") >= 1 && rankOf(oneWrongLetter, "բառարան") <= 6, "one wrong letter is corrected, got: " + joined(oneWrongLetter));
    expect(rankOf(oneWrongLetter, "բառավան") == 0, "the typed word is never suggested");

    std::vector<std::string> capitalised = standard->suggest("Բառավան", 15);
    expect(rankOf(capitalised, "Բառարան") >= 1, "an initial capital is kept, got: " + joined(capitalised));
    std::vector<std::string> allCapitals = standard->suggest("ԲԱՌԱՎԱՆ", 15);
    expect(rankOf(allCapitals, "ԲԱՌԱՐԱՆ") >= 1, "all capitals are kept, got: " + joined(allCapitals));

    std::vector<std::string> completion = standard->suggest("բառար", 15);
    expect(rankOf(completion, "բառարան") >= 1 && rankOf(completion, "բառարան") <= 3, "a prefix is completed to the dictionary entry, got: " + joined(completion));

    std::vector<std::string> swapped = standard->suggest("բառաարն", 15);
    expect(rankOf(swapped, "բառարան") >= 1 && rankOf(swapped, "բառարան") <= 3, "two swapped letters are corrected, got: " + joined(swapped));

    std::vector<std::string> split = standard->suggest("բառարանբառարան", 15);
    expect(rankOf(split, "բառարան բառարան") >= 1, "two joined words are split, got: " + joined(split));

    expect(standard->suggest("բառավան", 1).size() == 1, "the limit of one is respected");
    expect(standard->suggest("բառավան", 0).empty(), "a limit of zero returns nothing");
    for (const char *input : {"", "...", " ", "՞՛"}) expect(standard->suggest(input, 15).empty(), std::string("nothing is suggested for [") + input + "]");
    std::string tooLong;
    for (int i = 0; i < 49; i++) tooLong += "ա";
    expect(standard->suggest(tooLong, 15).empty(), "nothing is suggested for a 49-character word");

    std::ifstream compiledFile(argv[1], std::ios::binary);
    std::string valid((std::istreambuf_iterator<char>(compiledFile)), std::istreambuf_iterator<char>());
    expect(Dictionary::open(scratch + "/missing.fspl") == nullptr, "a missing file is rejected");
    expect(Dictionary::open(writeFile(scratch, "empty.fspl", "")) == nullptr, "an empty file is rejected");
    expect(Dictionary::open(writeFile(scratch, "truncated.fspl", valid.substr(0, valid.size() / 2))) == nullptr, "a truncated file is rejected");
    std::string wrongMagic = valid, wrongVersion = valid, wrongRoot = valid, wrongEdge = valid;
    wrongMagic[0] ^= 0x55;
    wrongVersion[4] ^= 0x55;
    wrongRoot[14] = wrongRoot[15] = char(0x7F);
    expect(Dictionary::open(writeFile(scratch, "magic.fspl", wrongMagic)) == nullptr, "a wrong magic number is rejected");
    expect(Dictionary::open(writeFile(scratch, "version.fspl", wrongVersion)) == nullptr, "a wrong version is rejected");
    expect(Dictionary::open(writeFile(scratch, "root.fspl", wrongRoot)) == nullptr, "a root outside the graph is rejected");
    uint32_t edgesOffsetInUnits;
    memcpy(&edgesOffsetInUnits, valid.data() + 7 * sizeof(uint32_t), sizeof(uint32_t));
    size_t edgesStart = sizeof(uint32_t) * edgesOffsetInUnits;
    for (size_t i = edgesStart + 40; i < edgesStart + 44; i++) wrongEdge[i] = char(0xFF);
    expect(Dictionary::open(writeFile(scratch, "edge.fspl", wrongEdge)) == nullptr, "an edge pointing outside the graph is rejected");
    expect(Dictionary::open(writeFile(scratch, "valid.fspl", valid)) != nullptr, "an untouched copy opens");

    printf("suggestion and file checks: %d failed\n", failureCount);
    return failureCount == 0 ? 0 : 1;
}
