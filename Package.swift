// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MyTourBoxConsole",
    platforms: [.macOS("27.0")],
    targets: [
        .executableTarget(
            name: "MyTourBoxConsole",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        )
    ]
)
