#!/bin/zsh
set -euo pipefail

# Nix provides the entry point and tooling. Xcode, codesign and hdiutil are
# macOS tools, so the build itself runs in the checkout. Prefer an explicit
# MACUP_ROOT, then the Git worktree containing the caller.
ROOT=${MACUP_ROOT:-$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null || true)}
if [[ -z "$ROOT" ]]; then
  ROOT=$PWD
fi
cd "$ROOT"
if [[ ! -f bundle.sh || ! -f lidlock.c || ! -f agent.plist.in ]]; then
  print -u2 "Run from the MacUp repository (or set MACUP_ROOT to it)."
  exit 2
fi

TMP_ROOT=${${TMPDIR:-/tmp}%/}

usage() {
  print -u2 "Usage: $0 [test|app|dmg]"
  exit 2
}

build_and_test_lidlock() {
  local tmp_dir
  tmp_dir=$(mktemp -d "$TMP_ROOT/macup-test.XXXXXX")
  {
    clang -Wall -Wextra -Werror -O2 -framework CoreFoundation -framework CoreGraphics -framework IOKit lidlock.c -o "$tmp_dir/lidlock"
    "$tmp_dir/lidlock" --test
  } always {
    rm -rf "$tmp_dir"
  }
}

case "${1:-}" in
  test)
    build_and_test_lidlock
    plutil -lint agent.plist.in
    ;;
  app)
    APP_OUT=${APP_OUT:-"$(mktemp -d "$TMP_ROOT/macup-app.XXXXXX")/MacUp.app"}
    APP_OUT="$APP_OUT" zsh bundle.sh
    test -s "$APP_OUT/Contents/PlugIns/MacUpControls.appex/Contents/Resources/Metadata.appintents/extract.actionsdata"
    codesign --verify --deep --strict "$APP_OUT"
    "$APP_OUT/Contents/MacOS/MacUp" --test
    ;;
  dmg)
    MACUP_ROOT="$ROOT" zsh "$0" test
    STAGING=$(mktemp -d "$TMP_ROOT/macup-dmg.XXXXXX")
    trap 'rm -rf "$STAGING"' EXIT
    APP_OUT="$STAGING/MacUp.app" MACUP_ROOT="$ROOT" zsh "$0" app
    mkdir -p dist
    rm -f dist/MacUp.dmg
    ln -s /Applications "$STAGING/Applications"
    cp README.md "$STAGING/README.md"
    hdiutil create -volname "MacUp" -srcfolder "$STAGING" -ov -format UDZO dist/MacUp.dmg
    hdiutil verify dist/MacUp.dmg
    ;;
  *)
    usage
    ;;
esac
