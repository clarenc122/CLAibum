// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "MELT", platforms: [.macOS(.v14)], products: [.executable(name: "MELT", targets: ["MELT"])], targets: [.executableTarget(name: "MELT", resources: [.copy("Resources/sweep.html")]), .testTarget(name: "MELTTests", dependencies: ["MELT"])])
