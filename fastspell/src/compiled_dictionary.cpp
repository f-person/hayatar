#include "compiled_dictionary.h"
#include <algorithm>
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

namespace fastspell {

std::unique_ptr<CompiledDictionary> CompiledDictionary::open(const std::string &path) {
    int descriptor = ::open(path.c_str(), O_RDONLY);
    if (descriptor < 0) return nullptr;
    struct stat status;
    if (fstat(descriptor, &status) != 0 || size_t(status.st_size) < sizeof(FileHeader)) {
        ::close(descriptor);
        return nullptr;
    }
    void *mapping = mmap(nullptr, size_t(status.st_size), PROT_READ, MAP_PRIVATE, descriptor, 0);
    ::close(descriptor);
    if (mapping == MAP_FAILED) return nullptr;

    std::unique_ptr<CompiledDictionary> dictionary(new CompiledDictionary());
    dictionary->mapping = mapping;
    dictionary->mappingBytes = size_t(status.st_size);
    dictionary->header = static_cast<const FileHeader *>(mapping);
    return dictionary->validateAndIndex() ? std::move(dictionary) : nullptr;
}

CompiledDictionary::~CompiledDictionary() {
    if (mapping) munmap(const_cast<void *>(mapping), mappingBytes);
}

bool CompiledDictionary::validateAndIndex() {
    if (header->magic != FileHeader::expectedMagic || header->version != FileHeader::currentVersion) return false;
    for (Section section : {header->edges, header->alphabet, header->ignoredCharacters, header->neighbouringKeys, header->replacements,
                            header->frequencyLevelRoots}) {
        if ((uint64_t(section.offset) + section.count) * sizeof(uint32_t) > mappingBytes) return false;
    }

    alphabet = sectionData(header->alphabet);
    size_t alphabetCount = header->alphabet.count;
    if (alphabetCount > maximumAlphabetSize) return false;
    for (size_t i = 1; i < alphabetCount; i++) if (alphabet[i - 1] >= alphabet[i]) return false;

    edges = reinterpret_cast<const Edge *>(sectionData(header->edges));
    uint32_t edgeCount = header->edges.count;
    if (edgeCount == 0 || !edges[edgeCount - 1].isLast()) return false;
    for (uint32_t root : {header->rootNode, header->allCapitalsOnlyRootNode, header->forbiddenRootNode, header->stemRootNode}) {
        if (root >= edgeCount) return false;
    }
    size_t levelCount = header->frequencyLevelRoots.count;
    if (levelCount != 0 && (levelCount != frequencyLevelCount || header->usedWordsRootNode >= edgeCount)) return false;
    for (size_t level = 0; level < levelCount; level++) {
        if (sectionData(header->frequencyLevelRoots)[level] >= edgeCount) return false;
    }
    for (uint32_t i = 1; i < edgeCount; i++) {
        uint8_t symbol = edges[i].symbol();
        if (symbol == 0 || symbol > alphabetCount || edges[i].target() >= edgeCount) return false;
    }

    const uint32_t *keys = sectionData(header->neighbouringKeys);
    if (header->neighbouringKeys.count % 2 != 0) return false;
    for (size_t i = 0; i < header->neighbouringKeys.count; i += 2) {
        neighbouringKeys.insert(keyPair(keys[i], keys[i + 1]));
        neighbouringKeys.insert(keyPair(keys[i + 1], keys[i]));
    }

    const uint32_t *record = sectionData(header->replacements);
    size_t remaining = header->replacements.count;
    constexpr size_t headerUnits = sizeof(ReplacementRecordHeader) / sizeof(uint32_t);
    while (remaining > 0) {
        if (remaining < headerUnits) return false;
        const ReplacementRecordHeader *recordHeader = reinterpret_cast<const ReplacementRecordHeader *>(record);
        uint64_t recordUnits = headerUnits + uint64_t(recordHeader->patternLength) + recordHeader->replacementLength;
        if (recordUnits > remaining || recordHeader->patternLength == 0) return false;
        const uint32_t *pattern = record + headerUnits;
        const uint32_t *replacement = pattern + recordHeader->patternLength;
        replacementRules.push_back(ReplacementRule{Text(pattern, replacement), Text(replacement, replacement + recordHeader->replacementLength),
                                                   (recordHeader->anchors & ReplacementAnchor::anchorsStart) != 0,
                                                   (recordHeader->anchors & ReplacementAnchor::anchorsEnd) != 0});
        record += recordUnits;
        remaining -= size_t(recordUnits);
    }
    return true;
}

uint8_t CompiledDictionary::symbolOf(CodePoint character) const {
    const uint32_t *end = alphabet + header->alphabet.count;
    const uint32_t *found = std::lower_bound(alphabet, end, uint32_t(character));
    return found != end && *found == character ? symbolAt(size_t(found - alphabet)) : 0;
}

bool CompiledDictionary::isIgnored(CodePoint character) const {
    const uint32_t *ignored = sectionData(header->ignoredCharacters);
    const uint32_t *end = ignored + header->ignoredCharacters.count;
    return std::find(ignored, end, uint32_t(character)) != end;
}

uint32_t CompiledDictionary::nodeAfter(uint32_t root, const Text &prefix, bool &exists) const {
    uint32_t node = root;
    exists = false;
    for (size_t i = 0; i < prefix.size(); i++) {
        const Edge *edge = edgeFor(node, symbolOf(prefix[i]));
        if (!edge) return 0;
        node = edge->target();
    }
    exists = true;
    return node;
}

bool CompiledDictionary::contains(uint32_t root, const Text &word) const {
    uint32_t node = root;
    bool endsWord = false;
    for (CodePoint character : word) {
        const Edge *edge = edgeFor(node, symbolOf(character));
        if (!edge) return false;
        endsWord = edge->endsWord();
        node = edge->target();
    }
    return endsWord;
}

unsigned CompiledDictionary::frequencyLevel(const Text &word) const {
    const uint32_t *roots = sectionData(header->frequencyLevelRoots);
    for (size_t level = header->frequencyLevelRoots.count; level > 0; level--) {
        if (contains(roots[level - 1], word)) return unsigned(level);
    }
    return 0;
}

CleanedWord CompiledDictionary::cleanedForLookup(const Text &input) const {
    Text kept;
    for (CodePoint c : input) if (!isIgnored(c)) kept.push_back(c);
    size_t start = 0;
    while (start < kept.size() && kept[start] == ' ') start++;
    size_t end = kept.size();
    while (end > start && kept[end - 1] == '.') end--;
    return CleanedWord{kept.substr(start, end - start), end < kept.size()};
}

}
