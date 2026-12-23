// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacUp",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/osbyrne/mac-app-updater.git", revision: "7fe327435c944a15a6d8770249287a972021101e")
    ],
    targets: [
        .executableTarget(
            name: "MacUp",
            dependencies: [.product(name: "MacAppUpdater", package: "mac-app-updater")],
            path: ".",
            exclude: ["MacUpControls.swift", "Makefile", "README.md", "build", "bundle.sh",
                      "control", "dist", "flake.lock", "flake.nix", "lidlock.c", "local.lidlock.plist.in", "web"],
            sources: ["MacUp.swift"]
        )
    ]
)
