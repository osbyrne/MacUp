# MacUp

Open **MacUp** to toggle **Keep awake** or **Keep unlocked**, read how it works, add it to the menu bar (optionally showing only when active), open Control Center settings to add the widgets, or enable **Activate at startup**. You can also open Control Center, choose Edit Controls, search for MacUp and add **Keep awake** and **Keep unlocked**.

<p>
  <img src="web/public/screenshots/macup-app.png" alt="MacUp window showing the Keep awake and Keep unlocked toggles" width="360">
  <img src="web/public/screenshots/macup-control-center.png" alt="MacUp Keep awake and Keep unlocked controls in macOS Control Center" width="360">
</p>

MacUp is a small menu-bar app plus a bundled `lidlock` background agent. The app registers the agent with macOS through ServiceManagement, so the agent starts at login and keeps running after the app window is closed or the app is quit. Closing the lid still works normally when neither mode is on. Use **Open at login** to launch the MacUp UI automatically, and **Activate at startup** to enable Keep awake at login.

By default, the login agent starts with normal sleep enabled unless **Activate at startup** is checked. When only **Keep awake** is on, the Mac stays awake even with its lid closed, and closing the lid explicitly locks the session and sleeps the display. When **Keep unlocked** is on, MacUp enables **Keep awake**, skips its lid lock, keeps the display awake for computer-use agents, and dims the built-in display brightness to 0 while the lid is closed (restoring it when the lid reopens). Anyone opening the lid may access your session. Manual locks, screen savers, and enforced macOS policies still apply; if macOS is set to require a password immediately in **System Settings > Lock Screen**, MacUp warns you with a shortcut to that setting. Turning off **Keep unlocked** leaves **Keep awake** on. Turning off **Keep awake** also turns off **Keep unlocked**. This uses a private login API, so verify locking and network access with a physical lid test after OS updates.

At 10% or less on battery, both **Keep awake** and **Keep unlocked** turn off and stay off until you enable them again. Turn them off before putting the Mac in a bag.

## App updates

Choose **Check for updates** in the window or menu bar. MacUp imports [AppUpdater](https://github.com/osbyrne/app-updater) through Swift Package Manager. At bundle time Nix supplies the versioned `app-updater-dist` output (helper + macOS dylib + manifest); MacUp copies the dylib from the manifest-declared path and signs it. It does not rebuild app-updater sources, know its compiler, or patch the dylib install name. A store-managed installation opens Nix App Store. Standalone installations check the latest GitHub release. The app verifies the GitHub SHA-256 digest and `MacUp.dmg.sig` against the Ed25519 public key bundled from `update-ed25519.pub` before mounting the image. The release workflow signs the final disk image using the repository’s `MAC_APP_UPDATE_KEY` secret. Older builds without this key need a one-time manual upgrade. Apple’s first-launch checks still apply.

The updater replaces the app and its Control Center extension, and the next launch re-registers the bundled LidLock agent. The login agent itself is managed by the app; there is no separately installed helper to update.

## Build

Use macOS 26 or later, full Xcode, rustup and an Apple Development signing identity. Point DEVELOPER_DIR at Xcode's Contents/Developer directory if needed. On first opening the app (or from the Permissions controls in the window), MacUp checks and prompts for both the background agent (Login Items) and administrator sleep-control permission, installing `/etc/sudoers.d/macup` for exactly these commands:

```sh
/usr/bin/pmset -a disablesleep 1
/usr/bin/pmset -a disablesleep 0
```

Use Nix for the build commands. Run them from the repository root:

```sh
nix run .#test     # agent checks and plist validation
nix run .#app      # build and verify a signed app in a temporary folder for local testing
nix run .#dmg      # package dist/MacUp.dmg
```

Local test builds are written to a temporary folder (`$TMPDIR`) and are never installed into Applications; install and update through the release `.dmg`, the website, or Nix App Store. The app registers its bundled login agent automatically. Approve MacUp in System Settings > General > Login Items if macOS asks. `nix develop` provides Bun and the formatting/linting tools. Nix is only the entry point: it still uses the host Xcode, Rust (through rustup), codesign and hdiutil, so macOS builds must run on a Mac with full Xcode.

The extension posts Darwin notifications to the agent. To test without the gallery, run `notifyutil -p com.osbyrne.macup.on`, `notifyutil -p com.osbyrne.macup.off`, `notifyutil -p com.osbyrne.macup.unlock.on`, or `notifyutil -p com.osbyrne.macup.unlock.off` and check status after a second.
