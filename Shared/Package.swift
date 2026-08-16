// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RoboticsProtocol",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "RoboticsProtocol", targets: ["RoboticsProtocol"])
    ],
    targets: [
        .target(name: "RoboticsProtocol"),
        .testTarget(
            name: "RoboticsProtocolTests",
            dependencies: ["RoboticsProtocol"]
        )
    ]
)
