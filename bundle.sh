#!/bin/zsh
set -euo pipefail
APP=build/WakeMac.app
VERSION=1.0
ARCH=$(uname -m)
IDENTITY=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning \
  | awk -F'"' '/Apple Development/ { print $2; exit }')}
IDENTITY=${IDENTITY:--}

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
xcrun swiftc -target "$ARCH-apple-macos26.0" WakeMac.swift -o "$APP/Contents/MacOS/WakeMac"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Wake Mac</string>
  <key>CFBundleDisplayName</key><string>Wake Mac</string>
  <key>CFBundleIdentifier</key><string>com.osbyrne.wakemac</string>
  <key>CFBundleExecutable</key><string>WakeMac</string>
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
EXT=$APP/Contents/PlugIns/WakeControls.appex
OBJ=build/controls
rm -rf "$OBJ"; mkdir -p "$OBJ" "$EXT/Contents/MacOS" "$EXT/Contents/Resources"
SRC=$PWD/WakeControls.swift
TOOLCHAIN=${DEVELOPER_DIR:-$(xcode-select -p)}/Toolchains/XcodeDefault.xctoolchain
print -r -- '["AppIntent","AppEntity","AppEnum","EntityQuery","TransientEntity","DynamicOptionsProvider","AppShortcutsProvider","AppIntentsPackage","ControlConfigurationIntent","SetValueIntent","ControlWidget"]' \
  > "$OBJ/protocols.json"
xcrun swiftc -target "$ARCH-apple-macos26.0" -swift-version 6 -O -wmo -parse-as-library \
  -application-extension -module-name WakeControls "$SRC" -o "$EXT/Contents/MacOS/WakeControls" \
  -Xlinker -e -Xlinker _NSExtensionMain \
  -emit-const-values-path "$OBJ/WakeControls.swiftconstvalues" \
  -Xfrontend -const-gather-protocols-file -Xfrontend "$OBJ/protocols.json"
print -r -- "$SRC" > "$OBJ/sources.txt"
print -r -- "$PWD/$OBJ/WakeControls.swiftconstvalues" > "$OBJ/constvals.txt"
xcrun appintentsmetadataprocessor --force --deployment-aware-processing \
  --output "$EXT/Contents/Resources" --toolchain-dir "$TOOLCHAIN" --module-name WakeControls \
  --sdk-root "$(xcrun --show-sdk-path)" --xcode-version "$(xcodebuild -version | awk '/Build version/ { print $3 }')" \
  --platform-family macOS --deployment-target 26.0 --target-triple "$ARCH-apple-macos26.0" \
  --source-file-list "$OBJ/sources.txt" --swift-const-vals-list "$OBJ/constvals.txt" \
  --binary-file "$EXT/Contents/MacOS/WakeControls" 2>&1 | { rg -v ' appintentsmetadataprocessor\[' || true; }

cat > "$EXT/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>WakeControls</string>
  <key>CFBundleDisplayName</key><string>Wake Mac</string>
  <key>CFBundleIdentifier</key><string>com.osbyrne.wakemac.controls</string>
  <key>CFBundleExecutable</key><string>WakeControls</string>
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
