#include "compiler.h"
#include "file_format.h"
#include "word_forms.h"
#include "word_graph_builder.h"
#include <algorithm>
#include <cmath>
#include <fstream>
#include <map>

namespace fastspell {

namespace {

class FileWriter {
public:
    FileWriter() : units(sizeof(FileHeader) / sizeof(uint32_t), 0) {}

    template <typename Range> Section append(const Range &values) {
        Section section{uint32_t(units.size()), uint32_t(values.size())};
        for (auto value : values) units.push_back(uint32_t(value));
        return section;
    }

    void write(const FileHeader &header, const std::string &path) {
        std::copy_n(reinterpret_cast<const uint32_t *>(&header), sizeof(FileHeader) / sizeof(uint32_t), units.begin());
        std::ofstream file(path, std::ios::binary);
        file.write(reinterpret_cast<const char *>(units.data()), std::streamsize(units.size() * sizeof(uint32_t)));
        if (!file) throw std::runtime_error("cannot write " + path);
    }

    size_t byteCount() const { return units.size() * sizeof(uint32_t); }

private:
    std::vector<uint32_t> units;
};

constexpr CodePoint lastCodePoint = 0x10FFFF;

Text alphabetOf(const WordForms &forms) {
    std::vector<bool> isUsed(lastCodePoint + 1, false);
    for (const WordList *list : {&forms.accepted, &forms.acceptedInAllCapitalsOnly, &forms.forbidden, &forms.stems}) {
        for (size_t i = 0; i < list->size(); i++) {
            for (CodePoint c : decodeUtf8((*list)[i])) {
                if (c > lastCodePoint) throw UnsupportedDictionary("the dictionary is not valid UTF-8");
                isUsed[c] = true;
            }
        }
    }
    Text alphabet;
    for (CodePoint c = 0; c <= lastCodePoint; c++) if (isUsed[c]) alphabet.push_back(c);
    if (alphabet.size() > maximumAlphabetSize) throw UnsupportedDictionary("too many distinct characters in the dictionary");
    return alphabet;
}

uint32_t addGraph(WordGraphBuilder &builder, const WordList &words, const Text &alphabet) {
    std::string symbols;
    for (size_t i = 0; i < words.size(); i++) {
        symbols.clear();
        for (CodePoint c : decodeUtf8(words[i])) {
            symbols.push_back(char(symbolAt(size_t(std::lower_bound(alphabet.begin(), alphabet.end(), c) - alphabet.begin()))));
        }
        builder.add(symbols);
    }
    return builder.finishGraph();
}

// The counted words the dictionary accepts, with their counts. A word written with a capital only because it
// began a sentence is counted under the lowercase form the dictionary holds.
std::map<std::string, uint64_t> usedWords(const std::string &countsPath, const WordForms &forms) {
    std::map<std::string, uint64_t> counts;
    std::ifstream table(countsPath);
    if (!table) throw std::runtime_error("cannot read " + countsPath);
    std::string row;
    while (std::getline(table, row)) {
        size_t tab = row.find('\t');
        if (tab == std::string::npos) continue;
        std::string word = row.substr(0, tab);
        uint64_t count = std::strtoull(row.c_str() + tab + 1, nullptr, 10);
        std::string lowercase = encodeUtf8(allLowercase(decodeUtf8(word)));
        if (forms.accepted.contains(lowercase)) counts[lowercase] += count;
        else if (forms.accepted.contains(word)) counts[word] += count;
    }
    return counts;
}

// Levels are even steps of the logarithm of the count, from 1 to the highest.
size_t frequencyLevelOf(uint64_t count, uint64_t highestCount) {
    if (count <= 1 || highestCount <= 1) return 1;
    double share = std::log(double(count)) / std::log(double(highestCount));
    return std::min(frequencyLevelCount, size_t(1 + share * double(frequencyLevelCount - 1)));
}

}

CompileReport compileDictionary(const std::string &affixPath, const std::string &dictionaryPath, const std::string &outputPath,
                                const std::string &countsPath) {
    return compileDictionaries({{affixPath, dictionaryPath}}, outputPath, countsPath);
}

CompileReport compileDictionaries(const std::vector<DictionaryFiles> &sources, const std::string &outputPath,
                                  const std::string &countsPath) {
    if (sources.empty()) throw std::runtime_error("no dictionary to compile");
    DictionarySource source = DictionarySource::load(sources[0].affixPath, sources[0].dictionaryPath);
    WordForms forms = expandWordForms(source);
    for (size_t i = 1; i < sources.size(); i++) {
        DictionarySource other = DictionarySource::load(sources[i].affixPath, sources[i].dictionaryPath);
        WordForms otherForms = expandWordForms(other);
        forms.accepted.addAll(otherForms.accepted);
        forms.acceptedInAllCapitalsOnly.addAll(otherForms.acceptedInAllCapitalsOnly);
        forms.forbidden.addAll(otherForms.forbidden);
        forms.stems.addAll(otherForms.stems);
        for (CodePoint character : other.ignoredCharacters) {
            if (source.ignoredCharacters.find(character) == Text::npos) source.ignoredCharacters.push_back(character);
        }
        source.keyboardRows.insert(source.keyboardRows.end(), other.keyboardRows.begin(), other.keyboardRows.end());
        source.replacements.insert(source.replacements.end(), other.replacements.begin(), other.replacements.end());
    }
    if (sources.size() > 1) {
        for (WordList *list : {&forms.accepted, &forms.acceptedInAllCapitalsOnly, &forms.forbidden, &forms.stems}) list->sortAndDeduplicate();
        WordList stillForbidden;
        for (size_t i = 0; i < forms.forbidden.size(); i++) {
            if (!forms.accepted.contains(forms.forbidden[i])) stillForbidden.add(decodeUtf8(forms.forbidden[i]));
        }
        stillForbidden.sortAndDeduplicate();
        forms.forbidden = stillForbidden;
    }
    Text alphabet = alphabetOf(forms);

    WordGraphBuilder builder;
    FileHeader header{};
    header.magic = FileHeader::expectedMagic;
    header.version = FileHeader::currentVersion;
    header.wordCount = uint32_t(forms.accepted.size());
    header.rootNode = addGraph(builder, forms.accepted, alphabet);
    header.allCapitalsOnlyRootNode = addGraph(builder, forms.acceptedInAllCapitalsOnly, alphabet);
    header.forbiddenRootNode = addGraph(builder, forms.forbidden, alphabet);
    header.stemRootNode = addGraph(builder, forms.stems, alphabet);

    std::vector<uint32_t> frequencyLevelRoots;
    size_t usedWordCount = 0;
    if (!countsPath.empty()) {
        std::map<std::string, uint64_t> counts = usedWords(countsPath, forms);
        usedWordCount = counts.size();
        uint64_t highestCount = 0;
        for (const auto &[word, count] : counts) highestCount = std::max(highestCount, count);
        std::vector<WordList> wordsOfLevel(frequencyLevelCount);
        WordList allUsedWords;
        for (const auto &[word, count] : counts) {
            Text text = decodeUtf8(word);
            wordsOfLevel[frequencyLevelOf(count, highestCount) - 1].add(text);
            allUsedWords.add(text);
        }
        for (WordList &words : wordsOfLevel) {
            words.sortAndDeduplicate();
            frequencyLevelRoots.push_back(addGraph(builder, words, alphabet));
        }
        allUsedWords.sortAndDeduplicate();
        header.usedWordsRootNode = addGraph(builder, allUsedWords, alphabet);
    }

    FileWriter writer;
    std::vector<uint32_t> edgeBits;
    for (Edge edge : builder.edges()) edgeBits.push_back(edge.bits);
    header.edges = writer.append(edgeBits);
    header.alphabet = writer.append(alphabet);
    header.ignoredCharacters = writer.append(source.ignoredCharacters);

    Text neighbouringKeys;
    for (const Text &row : source.keyboardRows) {
        for (size_t i = 0; i + 1 < row.size(); i++) {
            neighbouringKeys.push_back(row[i]);
            neighbouringKeys.push_back(row[i + 1]);
        }
    }
    header.neighbouringKeys = writer.append(neighbouringKeys);

    Text replacements;
    for (const Replacement &replacement : source.replacements) {
        replacements.push_back((replacement.anchorsStart ? ReplacementAnchor::anchorsStart : 0) | (replacement.anchorsEnd ? ReplacementAnchor::anchorsEnd : 0));
        replacements.push_back(CodePoint(replacement.pattern.size()));
        replacements.push_back(CodePoint(replacement.replacement.size()));
        replacements += replacement.pattern;
        replacements += replacement.replacement;
    }
    header.replacements = writer.append(replacements);
    header.frequencyLevelRoots = writer.append(frequencyLevelRoots);

    writer.write(header, outputPath);
    return CompileReport{forms.accepted.size(), usedWordCount, builder.edges().size(), writer.byteCount()};
}

}
