# iboard-lazarus: Lazarus/Free Pascal desktop client for an iboard blog.
# Needs fpc >= 3.2, lazbuild with the qt6 widgetset (lazarus-qt6, qt6pas)
# and post-article in PATH for writing.

BINDIR ?= $(HOME)/.local/bin
APPDIR ?= $(HOME)/.local/share/applications
ICONDIR ?= $(HOME)/.local/share/icons/hicolor/256x256/apps
LAZBUILD ?= lazbuild
WIDGETSET ?= qt6
BIN = build/iboard-lazarus
TEST_BIN = build/test/iboard_lazarus_test

# fpc.cfg may point at an old gcc for crtbeginS.o; the .lpi files read the
# current gcc's directory from IB_CRTDIR (-Fl$$Env(IB_CRTDIR)).
CRTDIR := $(patsubst %/,%,$(dir $(shell gcc -print-file-name=crtbeginS.o 2>/dev/null)))
export IB_CRTDIR = $(CRTDIR)

.PHONY: all test run screenshot install clean

all:
	$(LAZBUILD) --ws=$(WIDGETSET) iboard_lazarus.lpi

# The tests read src/ and must run from the project root.
test:
	$(LAZBUILD) tests/iboard_lazarus_test.lpi
	$(TEST_BIN)

run: all
	$(BIN)

# Renders the window without a display and saves it, for a quick look.
SHOT ?= build/screenshot.png
screenshot: all
	QT_QPA_PLATFORM=offscreen $(BIN) --screenshot $(SHOT)
	@echo $(SHOT)

# A copy, not a symlink: the binary is a git-ignored build artefact.
install: all
	install -Dm755 $(BIN) $(BINDIR)/iboard-lazarus
	sed 's|^Exec=.*|Exec=$(BINDIR)/iboard-lazarus|' iboard-lazarus.desktop > build/iboard-lazarus.desktop
	install -Dm644 build/iboard-lazarus.desktop $(APPDIR)/iboard-lazarus.desktop
	install -Dm644 icons/iboard-lazarus.png $(ICONDIR)/iboard-lazarus.png

clean:
	rm -rf build backup lib
