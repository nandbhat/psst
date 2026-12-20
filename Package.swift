// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CocoPaste",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "ClipboardCore"),
        .executableTarget(name: "CocoPaste", dependencies: ["ClipboardCore"]),
        .executableTarget(name: "HistoryChecks", dependencies: ["ClipboardCore"], path: "Tests/ClipboardCoreTests")
    ]
)
