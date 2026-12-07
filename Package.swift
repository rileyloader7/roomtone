// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Roomtone",
    platforms: [.macOS(.v14)],
    products: [.library(name: "RoomtoneCore", targets: ["RoomtoneCore"])],
    targets: [
        .target(name: "RoomtoneCore"),
        .testTarget(name: "RoomtoneCoreTests", dependencies: ["RoomtoneCore"])
    ]
)
