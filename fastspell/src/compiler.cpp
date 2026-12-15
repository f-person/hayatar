#include "compiler.h"
#include "file_format.h"
#include "word_forms.h"
#include "word_graph_builder.h"
#include <algorithm>
#include <fstream>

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

}

CompileReport compileDictionary(const std::string &affixPath, const std::string &dictionaryPath, const std::string &outputPath) {
    DictionarySource source = DictionarySource::load(affixPath, dictionaryPath);
    WordForms forms = expandWordForms(source);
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

    writer.write(header, outputPath);
    return CompileReport{forms.accepted.size(), builder.edges().size(), writer.byteCount()};
}

}
