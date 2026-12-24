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
            exclude: ["MacUpControls.swift", "README.md", "agent.plist.in", "build", "build.zsh", "bundle.sh",
                      "dist", "flake.lock", "flake.nix", "lidlock.c", "update-ed25519.pub", "web"],
            sources: ["MacUp.swift"]
        )
    ]
)
