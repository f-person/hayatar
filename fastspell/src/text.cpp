#include "text.h"

namespace fastspell {

Text decodeUtf8(std::string_view bytes) {
    Text text;
    text.reserve(bytes.size());
    size_t i = 0;
    while (i < bytes.size()) {
        unsigned char lead = bytes[i];
        int length = lead < 0x80 ? 1 : lead < 0xE0 ? 2 : lead < 0xF0 ? 3 : 4;
        if (lead >= 0x80 && lead < 0xC0) length = 1;
        if (i + length > bytes.size()) length = 1;
        CodePoint codePoint = length == 1 ? lead : lead & (0xFF >> (length + 1));
        for (int k = 1; k < length; k++) codePoint = (codePoint << 6) | (static_cast<unsigned char>(bytes[i + k]) & 0x3F);
        text.push_back(codePoint);
        i += length;
    }
    return text;
}

void appendUtf8(std::string &bytes, CodePoint codePoint) {
    if (codePoint < 0x80) {
        bytes += static_cast<char>(codePoint);
    } else if (codePoint < 0x800) {
        bytes += static_cast<char>(0xC0 | (codePoint >> 6));
        bytes += static_cast<char>(0x80 | (codePoint & 0x3F));
    } else if (codePoint < 0x10000) {
        bytes += static_cast<char>(0xE0 | (codePoint >> 12));
        bytes += static_cast<char>(0x80 | ((codePoint >> 6) & 0x3F));
        bytes += static_cast<char>(0x80 | (codePoint & 0x3F));
    } else {
        bytes += static_cast<char>(0xF0 | (codePoint >> 18));
        bytes += static_cast<char>(0x80 | ((codePoint >> 12) & 0x3F));
        bytes += static_cast<char>(0x80 | ((codePoint >> 6) & 0x3F));
        bytes += static_cast<char>(0x80 | (codePoint & 0x3F));
    }
}

std::string encodeUtf8(const Text &text) {
    std::string bytes;
    bytes.reserve(text.size() * 2);
    for (CodePoint codePoint : text) appendUtf8(bytes, codePoint);
    return bytes;
}

CodePoint lowercased(CodePoint c) {
    if (c >= 'A' && c <= 'Z') return c + 32;
    if (c >= 0xC0 && c <= 0xDE && c != 0xD7) return c + 32;
    if (c >= 0x391 && c <= 0x3A9 && c != 0x3A2) return c + 32;
    if (c >= 0x410 && c <= 0x42F) return c + 32;
    if (c >= 0x400 && c <= 0x40F) return c + 80;
    if (c >= 0x531 && c <= 0x556) return c + 48;
    return c;
}

CodePoint uppercased(CodePoint c) {
    if (c >= 'a' && c <= 'z') return c - 32;
    if (c >= 0xE0 && c <= 0xFE && c != 0xF7) return c - 32;
    if (c >= 0x3B1 && c <= 0x3C9 && c != 0x3C2) return c - 32;
    if (c >= 0x430 && c <= 0x44F) return c - 32;
    if (c >= 0x450 && c <= 0x45F) return c - 80;
    if (c >= 0x561 && c <= 0x586) return c - 48;
    return c;
}

Capitalisation capitalisationOf(const Text &word) {
    size_t uppercaseCount = 0, neutralCount = 0;
    for (CodePoint c : word) {
        if (isUppercase(c)) uppercaseCount++;
        else if (!isLowercase(c)) neutralCount++;
    }
    if (uppercaseCount == 0) return Capitalisation::none;
    if (uppercaseCount == 1 && isUppercase(word[0])) return Capitalisation::initial;
    if (uppercaseCount + neutralCount == word.size()) return Capitalisation::all;
    return Capitalisation::mixed;
}

Text allLowercase(Text word) {
    for (CodePoint &c : word) c = lowercased(c);
    return word;
}

Text withCapitalAt(Text word, size_t position) {
    if (position < word.size()) word[position] = uppercased(word[position]);
    return word;
}

bool isUppercase(CodePoint c) { return lowercased(c) != c; }
bool isLowercase(CodePoint c) { return uppercased(c) != c; }

}
