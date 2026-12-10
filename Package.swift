// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MenubarTimer",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Auto-updates from the appcast on the project's GitHub Pages site.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .executableTarget(
            name: "MenubarTimer",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/MenubarTimer",
            // Sparkle.framework is copied into Contents/Frameworks by build-app.sh.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        )
    ]
)
