// swift-tools-version:5.5

import PackageDescription

let package = Package(
    name: "Git",
    platforms: [.macOS(.v12)],
    products: [
        .library(name: "Git", targets: ["Git"]),
    ],
    dependencies: [],
    targets: [
        .target(name: "Git", dependencies: [], path: "Sources")
    ]
)
