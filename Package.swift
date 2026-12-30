// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacUp",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/osbyrne/app-updater.git", from: "1.1.0")
    ],
    targets: [
        .executableTarget(
            name: "MacUp",
            dependencies: [.product(name: "AppUpdater", package: "app-updater")],
            path: ".",
            exclude: ["MacUpControls.swift", "README.md", "agent.plist.in", "build.zsh", "bundle.sh",
                      "flake.lock", "flake.nix", "lidlock.c", "packaging", "scripts", "update-ed25519.pub", "web"],
            sources: ["MacUp.swift"]
        )
    ]
)
