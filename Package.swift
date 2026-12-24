// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "MacTrackPad",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "TrackCore"),
        .executableTarget(name: "MacTrackPad", dependencies: ["TrackCore"]),
        .testTarget(name: "TrackCoreTests", dependencies: ["TrackCore"]),
    ]
)
