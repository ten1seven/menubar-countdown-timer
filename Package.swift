// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MenubarTimer",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "MenubarTimer",
            path: "Sources/MenubarTimer"
        )
    ]
)
