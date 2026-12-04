// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "JayceNotchHub",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "JayceNotchHub", path: "Sources/JayceNotchHub")
    ]
)
