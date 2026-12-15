#pragma once
#include <cstdint>
#include <string>
#include <string_view>

namespace fastspell {

using CodePoint = char32_t;
using Text = std::u32string;

Text decodeUtf8(std::string_view bytes);
std::string encodeUtf8(const Text &text);
void appendUtf8(std::string &bytes, CodePoint codePoint);

// Case mapping for the scripts this version supports: Basic Latin, Latin-1, Greek, Cyrillic and Armenian.
CodePoint lowercased(CodePoint codePoint);
CodePoint uppercased(CodePoint codePoint);
bool isUppercase(CodePoint codePoint);
bool isLowercase(CodePoint codePoint);

// Hunspell's four ways a word can be capitalised; the spelling rules branch on it.
enum class Capitalisation { none, initial, all, mixed };
Capitalisation capitalisationOf(const Text &word);
Text allLowercase(Text word);
Text withCapitalAt(Text word, size_t position);

}
