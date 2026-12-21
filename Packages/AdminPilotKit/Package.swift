// swift-tools-version: 6.0
// What AdminPilot decides: no SwiftUI, UIKit or AppKit, so `swift test` runs it on the host
// (`agent-xcode help shape`). Its platforms are project.yml's deployment targets.
import PackageDescription

let package = Package(
    name: "AdminPilotKit",
    platforms: [.iOS("18.0"), .macOS("15.0")],
    products: [.library(name: "AdminPilotKit", targets: ["AdminPilotKit"])],
    targets: [
        .target(
            name: "AdminPilotKit",
        ),
        .testTarget(
            name: "AdminPilotKitTests",
            dependencies: [
                "AdminPilotKit",
            ]
        ),
    ]
)
