// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacUp",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/osbyrne/app-updater.git", revision: "15d3100f646260cf3dc127762d9de5db10b881e8")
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
