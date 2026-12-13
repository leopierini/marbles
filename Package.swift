// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Marbles",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "NoiseKit", targets: ["NoiseKit"]),
        .executable(name: "Marbles", targets: ["MarblesApp"]),
    ],
    targets: [
        .target(name: "NoiseKit"),
        .target(name: "MarblesContent", dependencies: ["NoiseKit"], path: "Content", resources: [.copy("evidence.json")]),
        .executableTarget(name: "MarblesApp", dependencies: ["NoiseKit", "MarblesContent"]),
        .testTarget(name: "MarblesAppTests", dependencies: ["MarblesApp", "MarblesContent", "NoiseKit"]),
        .testTarget(name: "NoiseKitTests", dependencies: ["NoiseKit"]),
    ],
    swiftLanguageModes: [.v5]
)
