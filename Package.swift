// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Beira",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Beira",
            path: "Sources/Beira",
            swiftSettings: [.unsafeFlags(["-Osize"])],
            linkerSettings: [.linkedFramework("Carbon")]
        ),
        .testTarget(name: "BeiraTests", dependencies: ["Beira"], path: "Tests/BeiraTests")
    ]
)
