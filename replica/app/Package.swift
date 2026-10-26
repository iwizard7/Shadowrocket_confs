// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "PermuteClone",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PermuteKit"),
        .executableTarget(name: "PermuteClone", dependencies: ["PermuteKit"]),
        .executableTarget(name: "RenderScreens", dependencies: ["PermuteKit"]),
        .testTarget(name: "PermuteKitTests", dependencies: ["PermuteKit"]),
    ]
)
