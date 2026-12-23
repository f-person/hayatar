// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HayatarKeyboardCore",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(name: "HayatarKeyboardCore", targets: ["HayatarKeyboardCore"]),
    ],
    targets: [
        .target(name: "HayatarKeyboardCore"),
        .testTarget(name: "HayatarKeyboardCoreTests", dependencies: ["HayatarKeyboardCore"]),
    ]
)
