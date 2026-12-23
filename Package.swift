// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacUp",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/osbyrne/mac-app-updater.git", revision: "82eda239751196b09e1117382311ead626fa555e")
    ],
    targets: [
        .executableTarget(
            name: "MacUp",
            dependencies: [.product(name: "MacAppUpdater", package: "mac-app-updater")],
            path: ".",
            exclude: ["MacUpControls.swift", "Makefile", "README.md", "build", "bundle.sh",
                      "control", "dist", "flake.lock", "flake.nix", "lidlock.c", "local.lidlock.plist.in", "update-ed25519.pub", "web"],
            sources: ["MacUp.swift"]
        )
    ]
)
