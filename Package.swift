// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacUp",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/osbyrne/mac-app-updater.git", revision: "5fa5fd76d14abc494c842c668937f84d58614c05")
    ],
    targets: [
        .executableTarget(
            name: "MacUp",
            dependencies: [.product(name: "MacAppUpdater", package: "mac-app-updater")],
            path: ".",
            exclude: ["MacUpControls.swift", "README.md", "agent.plist.in", "build.zsh", "bundle.sh",
                      "flake.lock", "flake.nix", "lidlock.c", "packaging", "scripts", "update-ed25519.pub", "web"],
            sources: ["MacUp.swift"]
        )
    ]
)
