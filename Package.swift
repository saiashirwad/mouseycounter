// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "mouseycounter",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "mouseycounter", targets: ["mouseycounter"])
    ],
    targets: [
        .executableTarget(name: "mouseycounter")
    ]
)
