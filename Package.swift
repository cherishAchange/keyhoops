// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "KeyHoops",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "KeyHoops", targets: ["KeyHoops"])
    ],
    targets: [
        .executableTarget(
            name: "KeyHoops",
            path: "Sources/KeyHoops",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
