// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SimpleTranscription",
    platforms: [.macOS("26.0")],
    targets: [
        .target(name: "TranscriptionCore"),
        .executableTarget(
            name: "SimpleTranscription",
            dependencies: ["TranscriptionCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "TranscriptionCoreTests", dependencies: ["TranscriptionCore"]),
    ]
)
