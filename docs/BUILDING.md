# Building Helix 0.13.1

## Linux

The Linux runtime is assembled from NASM x86-64 source and linked with the system C runtime. The GTK3 runner is a native host for the same engine.

Install NASM, GCC, Make, GTK3 development files, and the GUI test utilities (`xvfb`, `xdotool`, `xclip`). On Debian/Ubuntu-family systems, the build dependencies are available from the distribution repositories. Then run:

```bash
make linux
make test
make gui-test
```

`make test` runs language, overflow, parser, inline-test, text/UTF-8/input-boundary, file, module, bridge, assertion, dialog-fallback, and mocked llama.cpp tests. It does not download or execute a real GGUF model. `make gui-test` exercises the native app shell, button events, Enter and Unicode text input, and a GTK Yes/No dialog under Xvfb. The test pastes Unicode through the X clipboard. Python tests use a mock executable; the Telegram example needs an installed Python 3 interpreter and an environment token.

`make appimage` builds `dist/Helix-0.13.1-x86_64.AppImage`. It uses the 0.11.1_echo AppImage as a GTK dependency template and downloads the official `appimagetool` release into the user's cache when no local `appimagetool` is available. To select another compatible template or packager, set `HELIX_APPIMAGE_BASE` or `APPIMAGETOOL`.

## Linux system packages

The system packages contain x86-64 Linux binaries. On an x86-64 host, install NASM, GCC, GTK3 development files, `dpkg-dev`/`dpkg-shlibdeps`, RPM build tools, and `desktop-file-utils`, then run:

```bash
make linux-packages
# or build only one format:
make deb
make rpm
```

Outputs are `dist/helix_0.13.1-1_amd64.deb` and `dist/helix-0.13.1-1.x86_64.rpm`. Debian/Ubuntu users can install the DEB with `sudo apt install ./helix_0.13.1-1_amd64.deb`; RPM-based systems can install with `sudo dnf install ./helix-0.13.1-1.x86_64.rpm`.

The packages install the `helix` launcher, native GTK application, runtime, icons, desktop entry in the `Development` menu category, and the `text/x-helix` MIME type for `*.hlx`. A system-level default associates that MIME type with Helix, while per-user MIME preferences continue to take precedence. The packages refresh MIME/desktop/icon caches when the relevant utilities are present. They do not modify a user's `~/.config/mimeapps.list`.

The packages target x86-64, not ARM. On an ARM64 Debian/Ubuntu build host with the x86-64 cross compiler, GTK3 amd64 development files, and x86-64 runtime libraries installed, select the amd64 pkg-config files while building:

```bash
export PKG_CONFIG_LIBDIR=/usr/lib/x86_64-linux-gnu/pkgconfig:/usr/share/pkgconfig
make linux-packages CC=x86_64-linux-gnu-gcc PKG_CONFIG=pkg-config
```

The RPM helper uses a temporary compatibility rule to package the already-cross-compiled x86-64 payload; it does not alter the host's RPM configuration. Package installation and GUI behavior still need testing on native x86-64 Debian/Ubuntu and RPM-based distributions.

## Windows x64

Install NASM, MinGW-w64 x86-64, and NSIS 3. Then run:

```bash
make windows
make installer
```

The installer output is `dist/Helix-Setup-0.13.1-x64.exe`. It requests administrator approval through Windows UAC and installs the runtime, native runner, English documentation, examples, Python bot sample and `.hlx` file association into Program Files. The Windows build is cross-compiled in this environment; the graphical program and installer still need a real Windows smoke test.

## External GGUF runtime

Helix does not bundle llama.cpp or model weights. A local `llama-cli`/`llama-cli.exe` or unified `llama`/`llama.exe` installation must be available on `PATH` for the `llm` command. See [GGUF Models in Helix](GGUF.md) for the API and official upstream references.

## AppImage references

The Linux package is assembled from an AppDir by the official [AppImage appimagetool](https://github.com/AppImage/appimagetool). The AppImage project documents that the runtime launches the AppDir entry point and mounts its embedded filesystem image.
