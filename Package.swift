// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Scallion",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Scallion", targets: ["Scallion"])
    ],
    targets: [
        .executableTarget(
            name: "Scallion",
            path: "Sources/Scallion",
            resources: []
        )
    ]
)
