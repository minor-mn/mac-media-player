// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacMediaPlayer",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(
            name: "MacMediaPlayer",
            path: "Sources/MacMediaPlayer"
        )
    ]
)
