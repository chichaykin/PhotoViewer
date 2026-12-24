// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "PhotoViewer",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "PhotoViewerApp", targets: ["PhotoViewerApp"]),
        .library(name: "PhotoCoachCore", targets: ["PhotoCoachCore"]),
        .library(name: "MediaEngine", targets: ["MediaEngine"])
    ],
    targets: [
        .target(
            name: "PhotoCoachCore"
        ),
        .target(
            name: "MediaEngine",
            dependencies: ["PhotoCoachCore"]
        ),
        .executableTarget(
            name: "PhotoViewerApp",
            dependencies: ["PhotoCoachCore", "MediaEngine"]
        ),
        .testTarget(
            name: "PhotoViewerTests",
            dependencies: ["PhotoCoachCore", "MediaEngine"]
        )
    ]
)
