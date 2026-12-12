// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RicePaperCore",
    platforms: [.macOS(.v11)],
    targets: [
        .target(name: "RicePaperCore", path: "RicePaperCore"),
        .testTarget(name: "RicePaperCoreTests", dependencies: ["RicePaperCore"], path: "RicePaperTests")
    ]
)
