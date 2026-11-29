// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NTFSDriver",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "NTFSDriver",
            path: "Sources/NTFSDriver",
            linkerSettings: [
                .linkedFramework("DiskArbitration"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ]
)
