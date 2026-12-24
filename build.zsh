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

usage() {
  print -u2 "Usage: $0 [test|app|install|dmg]"
  exit 2
}

build_lidlock() {
  mkdir -p build
  clang -Wall -Wextra -Werror -O2 -framework CoreFoundation -framework IOKit lidlock.c -o build/lidlock
}

case "${1:-}" in
  test)
    build_lidlock
    ./build/lidlock --test
    plutil -lint agent.plist.in
    ;;
  app)
    zsh bundle.sh
    codesign --verify --deep --strict build/MacUp.app
    ;;
  install)
    MACUP_ROOT="$ROOT" "$0" test
    MACUP_ROOT="$ROOT" "$0" app
    mkdir -p "$HOME/Applications"
    ditto build/MacUp.app "$HOME/Applications/MacUp.app"
    open -gj "$HOME/Applications/MacUp.app" --args --background
    ;;
  dmg)
    MACUP_ROOT="$ROOT" "$0" test
    MACUP_ROOT="$ROOT" "$0" app
    rm -rf dist/dmg dist/MacUp.dmg
    mkdir -p dist/dmg
    ditto build/MacUp.app dist/dmg/MacUp.app
    ln -s /Applications dist/dmg/Applications
    cp README.md dist/dmg/README.md
    hdiutil create -volname "MacUp" -srcfolder dist/dmg -ov -format UDZO dist/MacUp.dmg
    hdiutil verify dist/MacUp.dmg
    ;;
  *)
    usage
    ;;
esac
