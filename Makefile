NASM ?= nasm
CC ?= gcc
PKG_CONFIG ?= pkg-config
WIN_CC ?= x86_64-w64-mingw32-gcc
CFLAGS ?= -no-pie
WINFLAGS ?= -municode -static

.PHONY: all linux windows installer appimage deb rpm linux-packages linux-package-binaries test gui-test linux-mime-test clean
all: linux
linux: dist/helix-linux-x86_64
windows: dist/helix-core.exe dist/helix.exe

dist/helix-text-win.obj: src/helix_text.asm
	mkdir -p dist
	$(NASM) -f win64 $< -o $@

# Standalone language engine used internally by the Windows GUI app.
dist/helix-core.exe: src/helix.asm src/helix_strings.inc dist/helix-text-win.obj
	mkdir -p dist
	$(NASM) -f win64 $< -o dist/helix-core.obj
	$(WIN_CC) $(WINFLAGS) dist/helix-core.obj dist/helix-text-win.obj -lshell32 -luser32 -lkernel32 -o $@

# Main Helix application: starts its integrated terminal, or opens a .hlx file.
dist/helix.exe: src/helix_terminal.asm
	mkdir -p dist
	$(NASM) -f win64 $< -o dist/helix-ui.obj
	$(WIN_CC) $(WINFLAGS) -mwindows dist/helix-ui.obj -lcomdlg32 -luser32 -lgdi32 -lkernel32 -o $@

dist/helix-text-linux.o: src/helix_text.asm
	mkdir -p dist
	$(NASM) -f elf64 $< -o $@

dist/helix-linux-x86_64: src/helix.asm src/helix_strings.inc dist/helix-text-linux.o
	mkdir -p dist
	$(NASM) -f elf64 $< -o dist/helix-linux-x86_64.o
	$(CC) $(CFLAGS) dist/helix-linux-x86_64.o dist/helix-text-linux.o -o $@

dist/helix-utf8-foundation: tests/utf8_foundation.asm dist/helix-text-linux.o
	mkdir -p dist
	$(NASM) -f elf64 $< -o dist/helix-utf8-foundation.o
	$(CC) $(CFLAGS) dist/helix-utf8-foundation.o dist/helix-text-linux.o -o $@

dist/helix-terminal-linux: src/helix_terminal_linux.c
	mkdir -p dist
	$(CC) -std=c11 -O2 -Wall -Wextra -Wpedantic $$($(PKG_CONFIG) --cflags gtk+-3.0) $< -o $@ $$($(PKG_CONFIG) --libs gtk+-3.0)

installer: dist/helix.exe dist/helix-core.exe
	makensis setup.nsi

appimage: dist/helix-linux-x86_64 dist/helix-terminal-linux
	packaging/build-appimage.sh

linux-package-binaries: dist/helix-linux-x86_64 dist/helix-terminal-linux

deb: linux-package-binaries
	packaging/build-linux-packages.sh deb

rpm: linux-package-binaries
	packaging/build-linux-packages.sh rpm

linux-packages: linux-package-binaries
	packaging/build-linux-packages.sh all

test: dist/helix-linux-x86_64 dist/helix-utf8-foundation
	bash tests/smoke.sh ./dist/helix-linux-x86_64
	bash tests/strings.sh ./dist/helix-linux-x86_64
	bash tests/bridges.sh ./dist/helix-linux-x86_64
	bash tests/llm.sh ./dist/helix-linux-x86_64
	bash tests/utf8_foundation.sh ./dist/helix-utf8-foundation
	bash tests/linux_mime_smoke.sh
	bash tests/linux_package_smoke.sh

linux-mime-test:
	bash tests/linux_mime_smoke.sh
	bash tests/linux_package_smoke.sh

gui-test: dist/helix-linux-x86_64 dist/helix-terminal-linux
	HELIX_GUI="$(abspath dist/helix-terminal-linux)" HELIX_CORE="$(abspath dist/helix-linux-x86_64)" bash tests/gui_smoke.sh

clean:
	rm -f dist/helix-linux-x86_64 dist/helix-linux-x86_64.o dist/helix-text-linux.o dist/helix-text-win.obj dist/helix-utf8-foundation dist/helix-utf8-foundation.o dist/helix-terminal-linux dist/helix-core.exe dist/helix-core.obj dist/helix.exe dist/helix-ui.obj dist/Helix-Setup-*.exe
