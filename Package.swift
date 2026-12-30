// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "Localhost", platforms: [.macOS(.v15)],
  targets: [
    .executableTarget(name: "Localhost", resources: [.copy("Drawings")]),
    .testTarget(name: "LocalhostTests", dependencies: ["Localhost"]),
  ])
