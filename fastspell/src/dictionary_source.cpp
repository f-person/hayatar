#include "dictionary_source.h"
#include <algorithm>
#include <fstream>
#include <sstream>

namespace fastspell {

bool contains(const FlagSet &flags, Flag flag) {
    return flag != 0 && std::binary_search(flags.begin(), flags.end(), flag);
}

bool CharacterClass::matches(CodePoint codePoint) const {
    if (kind == Kind::anyCharacter) return true;
    bool isMember = members.find(codePoint) != Text::npos;
    return isMember == (kind == Kind::oneOf);
}

bool AffixRule::conditionMatches(const Text &stem) const {
    if (condition.size() > stem.size()) return false;
    size_t offset = kind == AffixKind::prefix ? 0 : stem.size() - condition.size();
    for (size_t i = 0; i < condition.size(); i++) {
        if (!condition[i].matches(stem[offset + i])) return false;
    }
    return true;
}

namespace {

enum class FlagEncoding { singleByte, twoBytes, number, utf8 };

std::vector<std::string> readLines(const std::string &path) {
    std::ifstream file(path, std::ios::binary);
    if (!file) throw std::runtime_error("cannot open " + path);
    std::vector<std::string> lines;
    std::string line;
    while (std::getline(file, line)) {
        while (!line.empty() && (line.back() == '\r' || line.back() == '\n')) line.pop_back();
        lines.push_back(line);
    }
    if (!lines.empty() && lines[0].compare(0, 3, "\xEF\xBB\xBF") == 0) lines[0].erase(0, 3);
    return lines;
}

std::vector<std::string> fields(const std::string &line) {
    std::vector<std::string> result;
    size_t i = 0;
    while (i < line.size()) {
        while (i < line.size() && (line[i] == ' ' || line[i] == '\t')) i++;
        size_t start = i;
        while (i < line.size() && line[i] != ' ' && line[i] != '\t') i++;
        if (i > start) result.push_back(line.substr(start, i - start));
    }
    return result;
}

FlagSet decodeFlags(const std::string &bytes, FlagEncoding encoding) {
    FlagSet flags;
    switch (encoding) {
    case FlagEncoding::singleByte:
        for (unsigned char byte : bytes) flags.push_back(byte);
        break;
    case FlagEncoding::twoBytes:
        for (size_t i = 0; i + 1 < bytes.size(); i += 2) {
            flags.push_back((static_cast<unsigned char>(bytes[i]) << 8) | static_cast<unsigned char>(bytes[i + 1]));
        }
        break;
    case FlagEncoding::number: {
        std::stringstream stream(bytes);
        std::string item;
        while (std::getline(stream, item, ',')) flags.push_back(static_cast<Flag>(std::stoul(item)));
        break;
    }
    case FlagEncoding::utf8:
        for (CodePoint codePoint : decodeUtf8(bytes)) flags.push_back(codePoint);
        break;
    }
    std::sort(flags.begin(), flags.end());
    flags.erase(std::unique(flags.begin(), flags.end()), flags.end());
    return flags;
}

Flag decodeFlag(const std::string &bytes, FlagEncoding encoding) {
    FlagSet flags = decodeFlags(bytes, encoding);
    if (flags.empty()) throw UnsupportedDictionary("empty flag: " + bytes);
    return flags[0];
}

Text withoutIgnored(Text text, const Text &ignored) {
    if (ignored.empty()) return text;
    text.erase(std::remove_if(text.begin(), text.end(), [&](CodePoint c) { return ignored.find(c) != Text::npos; }), text.end());
    return text;
}

std::vector<CharacterClass> parseCondition(const std::string &bytes) {
    std::vector<CharacterClass> classes;
    if (bytes == ".") return classes;
    Text text = decodeUtf8(bytes);
    for (size_t i = 0; i < text.size(); i++) {
        CharacterClass characterClass;
        if (text[i] == '.') {
            characterClass.kind = CharacterClass::Kind::anyCharacter;
        } else if (text[i] == '[') {
            size_t close = text.find(U']', i);
            if (close == Text::npos) throw UnsupportedDictionary("unterminated condition: " + bytes);
            size_t first = i + 1;
            if (first < close && text[first] == '^') {
                characterClass.kind = CharacterClass::Kind::noneOf;
                first++;
            }
            characterClass.members = text.substr(first, close - first);
            i = close;
        } else {
            characterClass.members = Text(1, text[i]);
        }
        classes.push_back(characterClass);
    }
    return classes;
}

void loadAffixFile(const std::string &path, DictionarySource &source, FlagEncoding &flagEncoding) {
    std::vector<std::string> lines = readLines(path);
    for (size_t lineIndex = 0; lineIndex < lines.size(); lineIndex++) {
        std::vector<std::string> parts = fields(lines[lineIndex]);
        if (parts.empty() || parts[0][0] == '#') continue;
        const std::string &directive = parts[0];
        auto argument = [&]() -> const std::string & {
            if (parts.size() < 2) throw UnsupportedDictionary(directive + " needs a value");
            return parts[1];
        };
        auto location = [&] { return path + ":" + std::to_string(lineIndex + 1); };

        if (directive == "SET") {
            if (argument() != "UTF-8") throw UnsupportedDictionary("only SET UTF-8 is supported, found " + argument());
        } else if (directive == "FLAG") {
            const std::string &value = argument();
            if (value == "long") flagEncoding = FlagEncoding::twoBytes;
            else if (value == "num") flagEncoding = FlagEncoding::number;
            else if (value == "UTF-8") flagEncoding = FlagEncoding::utf8;
            else throw UnsupportedDictionary("unknown FLAG type " + value);
        } else if (directive == "LANG" || directive == "WORDCHARS" || directive == "TRY") {
            // LANG and WORDCHARS do not affect which words are accepted; TRY is unused because the
            // suggester tries every character of the dictionary.
            continue;
        } else if (directive == "KEY") {
            std::stringstream stream(argument());
            std::string row;
            while (std::getline(stream, row, '|')) if (!row.empty()) source.keyboardRows.push_back(decodeUtf8(row));
        } else if (directive == "IGNORE") {
            source.ignoredCharacters = decodeUtf8(argument());
        } else if (directive == "NEEDAFFIX") {
            source.needAffixFlag = decodeFlag(argument(), flagEncoding);
        } else if (directive == "FORBIDDENWORD") {
            source.forbiddenWordFlag = decodeFlag(argument(), flagEncoding);
        } else if (directive == "REP") {
            if (parts.size() == 2) continue;
            if (parts.size() < 3) throw UnsupportedDictionary("bad REP line at " + location());
            Replacement replacement;
            Text pattern = decodeUtf8(parts[1]);
            if (!pattern.empty() && pattern.front() == '^') { replacement.anchorsStart = true; pattern.erase(0, 1); }
            if (!pattern.empty() && pattern.back() == '$') { replacement.anchorsEnd = true; pattern.pop_back(); }
            replacement.pattern = pattern;
            replacement.replacement = decodeUtf8(parts[2]);
            std::replace(replacement.replacement.begin(), replacement.replacement.end(), U'_', U' ');
            if (!replacement.pattern.empty()) source.replacements.push_back(replacement);
        } else if (directive == "PFX" || directive == "SFX") {
            if (parts.size() < 4) throw UnsupportedDictionary("bad affix header at " + location());
            AffixKind kind = directive == "PFX" ? AffixKind::prefix : AffixKind::suffix;
            Flag flag = decodeFlag(parts[1], flagEncoding);
            bool allowsCrossProduct = parts[2][0] == 'Y';
            size_t ruleCount = std::stoul(parts[3]);
            for (size_t rule = 0; rule < ruleCount; rule++) {
                lineIndex++;
                if (lineIndex >= lines.size()) throw UnsupportedDictionary("affix class ends early at " + location());
                std::vector<std::string> ruleParts = fields(lines[lineIndex]);
                if (ruleParts.size() < 4 || ruleParts[0] != directive || decodeFlag(ruleParts[1], flagEncoding) != flag) {
                    throw UnsupportedDictionary("affix rule does not match its header at " + location());
                }
                AffixRule affix;
                affix.kind = kind;
                affix.flag = flag;
                affix.allowsCrossProduct = allowsCrossProduct;
                if (ruleParts[2] != "0") affix.stripped = decodeUtf8(ruleParts[2]);
                std::string appended = ruleParts[3];
                size_t slash = appended.find('/');
                if (slash != std::string::npos) {
                    affix.continuation = decodeFlags(appended.substr(slash + 1), flagEncoding);
                    appended.erase(slash);
                }
                affix.appended = withoutIgnored(decodeUtf8(appended), source.ignoredCharacters);
                if (affix.appended == U"0") affix.appended.clear();
                if (ruleParts.size() > 4) affix.condition = parseCondition(ruleParts[4]);
                (kind == AffixKind::prefix ? source.prefixes : source.suffixes).push_back(affix);
            }
        } else {
            throw UnsupportedDictionary("unsupported directive " + directive + " at " + location());
        }
    }
}

void loadDictionaryFile(const std::string &path, DictionarySource &source, FlagEncoding flagEncoding) {
    std::vector<std::string> lines = readLines(path);
    for (size_t lineIndex = 1; lineIndex < lines.size(); lineIndex++) {
        std::string line = lines[lineIndex];
        // Morphological fields start at " xx:" or after a tab; this version ignores their content.
        size_t cut = std::string::npos;
        for (size_t colon = line.find(':'); colon != std::string::npos; colon = line.find(':', colon + 1)) {
            if (colon > 3 && (line[colon - 3] == ' ' || line[colon - 3] == '\t')) {
                cut = colon - 3;
                break;
            }
        }
        size_t tab = line.find('\t');
        if (tab != std::string::npos && tab < cut) cut = tab;
        if (cut != std::string::npos) line.erase(cut);
        while (!line.empty() && (line.back() == ' ' || line.back() == '\t')) line.pop_back();

        std::string flagBytes;
        for (size_t slash = line.find('/'); slash != std::string::npos; slash = line.find('/', slash)) {
            if (slash == 0) { slash++; continue; }
            if (line[slash - 1] == '\\') { line.erase(slash - 1, 1); continue; }
            flagBytes = line.substr(slash + 1);
            line.erase(slash);
            break;
        }
        Entry entry;
        entry.word = withoutIgnored(decodeUtf8(line), source.ignoredCharacters);
        entry.flags = decodeFlags(flagBytes, flagEncoding);
        if (!entry.word.empty()) source.entries.push_back(entry);
    }
}

}

DictionarySource DictionarySource::load(const std::string &affixPath, const std::string &dictionaryPath) {
    DictionarySource source;
    FlagEncoding flagEncoding = FlagEncoding::singleByte;
    loadAffixFile(affixPath, source, flagEncoding);
    loadDictionaryFile(dictionaryPath, source, flagEncoding);
    return source;
}

}
