// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DeepXMac",
    platforms: [.macOS("12.3")],
    products: [.executable(name: "DeepXMac", targets: ["DeepXMac"])],
    targets: [
        .executableTarget(
            name: "DeepXMac",
            path: "Sources/DeepXMac",
            resources: [.process("Resources")],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Vision"),
                .linkedFramework("ImageIO"),
                .linkedFramework("SceneKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Speech"),
                .linkedLibrary("sqlite3"),
                .linkedFramework("Security")
            ]
        )
    ]
)
