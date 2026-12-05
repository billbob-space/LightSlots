// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TC421Kit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "TC421Kit", targets: ["TC421Kit"]),
        .library(name: "LightSlotsCore", targets: ["LightSlotsCore"]),
        .library(name: "TC421Simulator", targets: ["TC421Simulator"]),
        .executable(name: "tc421", targets: ["tc421"]),
    ],
    targets: [
        .target(name: "TC421Kit"),
        .target(name: "LightSlotsCore", dependencies: ["TC421Kit"]),
        .target(name: "TC421CLI", dependencies: ["TC421Kit"]),
        .executableTarget(name: "tc421", dependencies: ["TC421CLI", "TC421Kit"]),
        .target(name: "TC421Simulator", dependencies: ["TC421Kit"], path: "Tests/TC421Simulator"),
        .testTarget(
            name: "TC421KitTests",
            dependencies: ["TC421Kit", "TC421Simulator"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(name: "LightSlotsCoreTests", dependencies: ["LightSlotsCore", "TC421Kit", "TC421Simulator"]),
        .testTarget(name: "TC421CLITests", dependencies: ["TC421CLI", "TC421Kit", "TC421Simulator"]),
    ]
)
