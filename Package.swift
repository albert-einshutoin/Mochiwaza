// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Mochiwaza", platforms: [.macOS(.v14)],
    products: [
        .library(name: "Mochiwaza", targets: ["Mochiwaza"]),
        .executable(name: "mochiwaza", targets: ["MochiwazaCLI"])
    ],
    targets: [
        .target(name: "Mochiwaza"),
        .executableTarget(name: "MochiwazaCLI", dependencies: ["Mochiwaza"]),
        .testTarget(name: "MochiwazaTests", dependencies: ["Mochiwaza"])
    ]
)
