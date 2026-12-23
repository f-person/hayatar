// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "fastspell",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(name: "fastspell", targets: ["fastspell"]),
    ],
    targets: [
        .target(
            name: "fastspell",
            path: ".",
            exclude: ["README.md", "build.sh", "tests", "tools"],
            sources: ["src"],
            publicHeadersPath: "include"),
    ],
    cxxLanguageStandard: .cxx17
)
