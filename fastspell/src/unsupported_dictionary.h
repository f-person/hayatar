#pragma once
#include <stdexcept>

namespace fastspell {

// Thrown by the compiler for a dictionary that uses a Hunspell feature this version does not implement.
struct UnsupportedDictionary : std::runtime_error {
    using std::runtime_error::runtime_error;
};

}
