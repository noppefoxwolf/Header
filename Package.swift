// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

var products: [Product] = []

var targets: [Target] = [
    .target(
        name: "HeaderCore"
    ),
    .testTarget(
        name: "HeaderCoreTests",
        dependencies: ["HeaderCore"]
    ),
]

#if !os(Linux)
products.append(
    .library(
        name: "Header",
        targets: ["Header"]
    )
)
targets.append(contentsOf: [
    .target(
        name: "Header",
        dependencies: ["HeaderCore"]
    ),
    .testTarget(
        name: "HeaderTests",
        dependencies: ["Header", "HeaderCore"]
    ),
])
#endif

let package = Package(
    name: "Header",
    platforms: [.iOS(.v18)],
    products: products,
    targets: targets
)
