// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Copu",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Copu", path: "Sources/Copu"),
        .testTarget(name: "CopuTests", dependencies: ["Copu"], path: "Tests/CopuTests"),
    ]
)
