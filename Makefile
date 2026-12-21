DEST = $(HOME)/Library/Application Support/LidLock
AGENT = $(HOME)/Library/LaunchAgents/local.lidlock.plist

.PHONY: all test install
all: build/lidlock build/local.lidlock.plist

build/lidlock: lidlock.c
	mkdir -p build
	clang -Wall -Wextra -Werror -O2 -framework CoreFoundation -framework IOKit $< -o $@

build/local.lidlock.plist: local.lidlock.plist.in
	mkdir -p build
	sed 's|@EXECUTABLE@|$(DEST)/lidlock|' $< > $@

test: all
	build/lidlock --test
	zsh -n control
	plutil -lint build/local.lidlock.plist

install: test app
	mkdir -p "$(HOME)/Applications"
	ditto build/MacUp.app "$(HOME)/Applications/MacUp.app"
	open -gj "$(HOME)/Applications/MacUp.app" --args --reload
	mkdir -p "$(DEST)" "$(HOME)/Library/LaunchAgents"
	install -m 755 build/lidlock control "$(DEST)/"
	install -m 644 build/local.lidlock.plist "$(AGENT)"

.PHONY: app dmg
app:
	zsh bundle.sh
	codesign --verify --deep --strict build/MacUp.app

dmg: test app
	rm -rf dist/dmg dist/MacUp.dmg
	mkdir -p dist/dmg/Agent
	ditto build/MacUp.app dist/dmg/MacUp.app
	ln -s /Applications dist/dmg/Applications
	cp build/lidlock control build/local.lidlock.plist dist/dmg/Agent/
	cp README.md dist/dmg/README.md
	hdiutil create -volname "MacUp" -srcfolder dist/dmg -ov -format UDZO dist/MacUp.dmg
	hdiutil verify dist/MacUp.dmg
