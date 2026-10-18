// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Tock",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Tock", path: "Sources/Tock", resources: [.process("Resources")]),
        .testTarget(name: "TockTests", dependencies: ["Tock"], path: "Tests/TockTests"),
    ]
)
