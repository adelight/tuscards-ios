// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TusCekirdek",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "TusCekirdek", targets: ["TusCekirdek"])],
    targets: [
        .target(name: "TusCekirdek"),
        .testTarget(name: "TusCekirdekTests", dependencies: ["TusCekirdek"], resources: [.copy("Ornek")]),
    ]
)
