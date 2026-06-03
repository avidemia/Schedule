// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Schedule",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "Schedule",
            path: "Sources/Schedule"
        )
    ]
)
