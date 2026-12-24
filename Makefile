.PHONY: all test install
all: build/lidlock

build/lidlock: lidlock.c
	mkdir -p build
	clang -Wall -Wextra -Werror -O2 -framework CoreFoundation -framework IOKit $< -o $@

test: all
	build/lidlock --test
	plutil -lint agent.plist.in

install: test app
	mkdir -p "$(HOME)/Applications"
	ditto build/MacUp.app "$(HOME)/Applications/MacUp.app"
	open -gj "$(HOME)/Applications/MacUp.app" --args --background

.PHONY: app dmg
app:
	zsh bundle.sh
	codesign --verify --deep --strict build/MacUp.app

dmg: test app
	rm -rf dist/dmg dist/MacUp.dmg
	mkdir -p dist/dmg
	ditto build/MacUp.app dist/dmg/MacUp.app
	ln -s /Applications dist/dmg/Applications
	cp README.md dist/dmg/README.md
	hdiutil create -volname "MacUp" -srcfolder dist/dmg -ov -format UDZO dist/MacUp.dmg
	hdiutil verify dist/MacUp.dmg
