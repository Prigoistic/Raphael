// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "raphael-cli",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "RaphaelContext"),
        .executableTarget(name: "raphael", dependencies: ["RaphaelContext"]),
        .testTarget(name: "RaphaelContextTests", dependencies: ["RaphaelContext"]),
    ],
    swiftLanguageModes: [.v5]
)
