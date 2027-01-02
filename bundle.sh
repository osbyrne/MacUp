#!/bin/zsh
set -euo pipefail
TMP_ROOT=${${TMPDIR:-/tmp}%/}
WORK_DIR=$(mktemp -d "$TMP_ROOT/macup-bundle.XXXXXX")
trap 'rm -rf "$WORK_DIR"' EXIT
if [[ -n "${APP_OUT:-}" ]]; then
  APP=$APP_OUT
else
  APP="$(mktemp -d "$TMP_ROOT/macup-app.XXXXXX")/MacUp.app"
fi
VERSION=${VERSION:-1.8.0}
ARCH=$(uname -m)
IDENTITY=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning \
  | awk -F'"' '/Apple Development/ { print $2; exit }')}
IDENTITY=${IDENTITY:--}

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Library/LaunchAgents"
cp update-ed25519.pub "$APP/Contents/Resources/"
cp agent.plist.in "$APP/Contents/Library/LaunchAgents/com.osbyrne.macup.agent.plist"
swift build -c release --product MacUp
cp "$(swift build -c release --show-bin-path)/MacUp" "$APP/Contents/MacOS/MacUp"
clang -Wall -Wextra -Werror -O2 -framework CoreFoundation -framework CoreGraphics -framework IOKit lidlock.c -o "$APP/Contents/MacOS/lidlock"
codesign --force --sign "$IDENTITY" "$APP/Contents/MacOS/lidlock"
UPDATER="$APP/Contents/Frameworks/libapp_updater.dylib"
mkdir -p "$APP/Contents/Frameworks"
# The updater is a versioned distribution boundary. Consume the named
# app-updater-dist output and its manifest; never invoke app-updater's
# internal build scripts or rebuild its sources here.
if ! command -v nix >/dev/null 2>&1; then
  print -u2 "Nix is required to obtain the app-updater distribution."
  exit 1
fi
UPDATER_DIST=$(nix build --no-link --print-out-paths .#app-updater-dist)
UPDATER_LIBRARY_REL=$(/usr/bin/plutil -extract artifacts.library.path raw -o - "$UPDATER_DIST/share/app-updater/manifest.json")
if [[ -z "$UPDATER_LIBRARY_REL" || "$UPDATER_LIBRARY_REL" == /* || "$UPDATER_LIBRARY_REL" == *..* ]]; then
  print -u2 "Invalid app-updater library path in manifest: $UPDATER_LIBRARY_REL"
  exit 1
fi
cp "$UPDATER_DIST/$UPDATER_LIBRARY_REL" "$UPDATER"
chmod u+w "$UPDATER"
codesign --force --sign "$IDENTITY" "$UPDATER"

ICON=$WORK_DIR/AppIcon.icon
rm -rf "$ICON"
mkdir -p "$ICON/Assets"
xcrun swift - "$ICON/Assets/cup.png" <<'SWIFT'
import AppKit

let outPath = CommandLine.arguments[1]
let px = 1024
let s = CGFloat(px)
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? NSColor.systemBlue
let config = NSImage.SymbolConfiguration(pointSize: s * 0.44, weight: .medium)
    .applying(.init(paletteColors: [accent]))
if let sym = NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: nil)?
    .withSymbolConfiguration(config)
{
    let symSize = sym.size
    let symRect = NSRect(
        x: (s - symSize.width) / 2,
        y: (s - symSize.height) / 2,
        width: symSize.width,
        height: symSize.height
    )
    sym.draw(in: symRect)
}

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: outPath))
SWIFT

cat > "$ICON/icon.json" <<'JSON'
{
  "fill": {
    "automatic-gradient": "srgb:1.00000,1.00000,1.00000,1.00000"
  },
  "groups": [
    {
      "layers": [
        {
          "glass": true,
          "image-name": "cup.png",
          "name": "cup"
        }
      ],
      "shadow": {
        "kind": "neutral",
        "opacity": 0.35
      },
      "translucency": {
        "enabled": true,
        "value": 0.4
      }
    }
  ],
  "supported-platforms": {
    "squares": "shared"
  }
}
JSON

xcrun actool "$ICON" \
  --compile "$APP/Contents/Resources" \
  --platform macosx \
  --minimum-deployment-target 26.0 \
  --target-device mac \
  --app-icon AppIcon \
  --output-partial-info-plist "$WORK_DIR/AppIcon-partial.plist" >/dev/null

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>MacUp</string>
  <key>CFBundleDisplayName</key><string>MacUp</string>
  <key>CFBundleIdentifier</key><string>com.osbyrne.macup</string>
  <key>CFBundleExecutable</key><string>MacUp</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

# Control Center extension, built the way Xcode would: the entry point must be
# _NSExtensionMain (Swift's own main crashes at launch), and the App Intents
# metadata must be extracted or the system can't run the controls' intents.
EXT=$APP/Contents/PlugIns/MacUpControls.appex
OBJ=$WORK_DIR/controls
rm -rf "$OBJ"; mkdir -p "$OBJ" "$EXT/Contents/MacOS" "$EXT/Contents/Resources"
SRC=$PWD/MacUpControls.swift
TOOLCHAIN=${DEVELOPER_DIR:-$(xcode-select -p)}/Toolchains/XcodeDefault.xctoolchain
print -r -- '["AppIntent","AppEntity","AppEnum","EntityQuery","TransientEntity","DynamicOptionsProvider","AppShortcutsProvider","AppIntentsPackage","ControlConfigurationIntent","SetValueIntent","ControlWidget"]' \
  > "$OBJ/protocols.json"
xcrun swiftc -target "$ARCH-apple-macos26.0" -swift-version 6 -O -wmo -parse-as-library \
  -application-extension -module-name MacUpControls "$SRC" -o "$EXT/Contents/MacOS/MacUpControls" \
  -Xlinker -e -Xlinker _NSExtensionMain \
  -emit-const-values-path "$OBJ/MacUpControls.swiftconstvalues" \
  -Xfrontend -const-gather-protocols-file -Xfrontend "$OBJ/protocols.json"
print -r -- "$SRC" > "$OBJ/sources.txt"
print -r -- "$OBJ/MacUpControls.swiftconstvalues" > "$OBJ/constvals.txt"
if ! xcrun appintentsmetadataprocessor --force --deployment-aware-processing \
  --output "$EXT/Contents/Resources" --toolchain-dir "$TOOLCHAIN" --module-name MacUpControls \
  --sdk-root "$(xcrun --show-sdk-path)" --xcode-version "$(xcodebuild -version | awk '/Build version/ { print $3 }')" \
  --platform-family macOS --deployment-target 26.0 --target-triple "$ARCH-apple-macos26.0" \
  --source-file-list "$OBJ/sources.txt" --swift-const-vals-list "$OBJ/constvals.txt" \
  --binary-file "$EXT/Contents/MacOS/MacUpControls" >"$OBJ/appintents.log" 2>&1; then
  cat "$OBJ/appintents.log" >&2
  exit 1
fi
/usr/bin/grep -v ' appintentsmetadataprocessor\[' "$OBJ/appintents.log" || true
ACTIONS_DATA="$EXT/Contents/Resources/Metadata.appintents/extract.actionsdata"
if [[ ! -s "$ACTIONS_DATA" ]] \
  || ! /usr/bin/grep -q '"SetAwake"' "$ACTIONS_DATA" \
  || ! /usr/bin/grep -q '"SetUnlocked"' "$ACTIONS_DATA"; then
  print -u2 "App Intents metadata missing or incomplete at $ACTIONS_DATA"
  cat "$OBJ/appintents.log" >&2
  exit 1
fi

cat > "$EXT/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>MacUpControls</string>
  <key>CFBundleDisplayName</key><string>MacUp</string>
  <key>CFBundleIdentifier</key><string>com.osbyrne.macup.controls</string>
  <key>CFBundleExecutable</key><string>MacUpControls</string>
  <key>CFBundlePackageType</key><string>XPC!</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSExtension</key><dict>
    <key>NSExtensionPointIdentifier</key><string>com.apple.widgetkit-extension</string>
  </dict>
</dict></plist>
PLIST

cat > "$OBJ/controls.entitlements" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>com.apple.security.app-sandbox</key><true/>
</dict></plist>
PLIST

# Inside out: the extension first, then the app that seals it.
codesign --force --sign "$IDENTITY" --entitlements "$OBJ/controls.entitlements" "$EXT"
codesign --force --sign "$IDENTITY" "$APP"
echo "Built $APP (signed: $IDENTITY)"
