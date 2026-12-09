// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "QuickTranslate",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "QuickTranslateCore",
            targets: ["QuickTranslateCore"]
        ),
        .executable(
            name: "QuickTranslate",
            targets: ["QuickTranslate"]
        )
    ],
    targets: [
        .target(
            name: "QuickTranslateCore"
        ),
        .executableTarget(
            name: "QuickTranslate",
            dependencies: ["QuickTranslateCore"]
        ),
        .testTarget(
            name: "QuickTranslateTests",
            dependencies: ["QuickTranslateCore"]
        )
    ]
)
