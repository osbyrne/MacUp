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
	ditto build/WakeMac.app "$(HOME)/Applications/WakeMac.app"
	open -gj "$(HOME)/Applications/WakeMac.app"
	mkdir -p "$(DEST)" "$(HOME)/Library/LaunchAgents"
	install -m 755 build/lidlock control "$(DEST)/"
	install -m 644 build/local.lidlock.plist "$(AGENT)"

.PHONY: app
app:
	zsh bundle.sh
	codesign --verify --deep --strict build/WakeMac.app
