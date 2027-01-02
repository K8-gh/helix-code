#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${HELIX_VERSION:-0.13.1}"
RELEASE="1"
MODE="${1:-all}"
DIST="$ROOT/dist"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/helix-linux-packages.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

case "$MODE" in
  deb|rpm|all) ;;
  *) echo "Usage: $0 [deb|rpm|all]" >&2; exit 2 ;;
esac

CORE="$DIST/helix-linux-x86_64"
GUI="$DIST/helix-terminal-linux"
for binary in "$CORE" "$GUI"; do
  if [[ ! -x "$binary" ]]; then
    echo "Required Linux x86-64 binary is missing: $binary (build with make linux-package-binaries)" >&2
    exit 1
  fi
  if ! file "$binary" | grep -q 'x86-64'; then
    echo "Expected an x86-64 Linux executable: $binary" >&2
    file "$binary" >&2 || true
    exit 1
  fi
done

PAYLOAD="$WORK/payload"
install -d "$PAYLOAD/usr/bin" \
  "$PAYLOAD/usr/libexec/helix" \
  "$PAYLOAD/usr/share/applications" \
  "$PAYLOAD/usr/share/mime/packages" \
  "$PAYLOAD/usr/share/icons/hicolor/512x512/apps" \
  "$PAYLOAD/usr/share/icons/hicolor/512x512/mimetypes" \
  "$PAYLOAD/usr/share/doc/helix/docs" \
  "$PAYLOAD/usr/share/doc/helix/examples" \
  "$PAYLOAD/usr/share/doc/helix" \
  "$PAYLOAD/usr/share/licenses/helix"
install -m 0755 "$ROOT/packaging/helix-system" "$PAYLOAD/usr/bin/helix"
install -m 0755 "$CORE" "$PAYLOAD/usr/libexec/helix/helix-linux-x86_64"
install -m 0755 "$GUI" "$PAYLOAD/usr/libexec/helix/helix-terminal-linux"
install -m 0644 "$ROOT/packaging/helix-system.desktop" "$PAYLOAD/usr/share/applications/helix.desktop"
install -m 0644 "$ROOT/packaging/helix-mimeapps.list" "$PAYLOAD/usr/share/applications/mimeapps.list"
install -m 0644 "$ROOT/packaging/helix.xml" "$PAYLOAD/usr/share/mime/packages/k8-gh-helix.xml"
install -m 0644 "$ROOT/assets/helix-icon.png" "$PAYLOAD/usr/share/icons/hicolor/512x512/apps/helix.png"
install -m 0644 "$ROOT/assets/helix-source-file.png" \
  "$PAYLOAD/usr/share/icons/hicolor/512x512/mimetypes/k8-gh-helix-source.png"
install -m 0644 "$ROOT/README.md" "$ROOT/GUIDE.md" "$ROOT/CHANGELOG.md" \
  "$PAYLOAD/usr/share/doc/helix/"
install -m 0644 "$ROOT/LICENSE" "$PAYLOAD/usr/share/doc/helix/copyright"
install -m 0644 "$ROOT/LICENSE" "$PAYLOAD/usr/share/licenses/helix/LICENSE"
install -m 0644 "$ROOT/docs/BUILDING.md" "$ROOT/docs/GGUF.md" "$ROOT/docs/STRING_FOUNDATION.md" \
  "$PAYLOAD/usr/share/doc/helix/docs/"
install -m 0644 "$ROOT"/examples/*.hlx "$ROOT"/examples/*.py \
  "$PAYLOAD/usr/share/doc/helix/examples/"

build_deb() {
  command -v dpkg-deb >/dev/null 2>&1 || { echo 'dpkg-deb is required to build the DEB package.' >&2; exit 1; }
  command -v dpkg-shlibdeps >/dev/null 2>&1 || { echo 'dpkg-shlibdeps is required to determine ELF dependencies.' >&2; exit 1; }
  local shlib_output depends debroot out depwork
  depwork="$WORK/shlibdeps"
  install -d "$depwork/debian"
  cat > "$depwork/debian/control" <<'EOF'
Source: helix
Section: devel
Priority: optional
Maintainer: Helix Project <K8-gh@users.noreply.github.com>
Standards-Version: 4.6.2
Package: helix
Architecture: amd64
Description: Helix package dependency scan context
EOF
  shlib_output="$(cd "$depwork" && dpkg-shlibdeps -O -e"$CORE" -e"$GUI")"
  depends="${shlib_output#shlibs:Depends=}"
  depends="${depends%%$'\n'*}"
  [[ -n "$depends" ]] || { echo "dpkg-shlibdeps returned no dependencies: $shlib_output" >&2; exit 1; }
  depends="$depends, shared-mime-info, desktop-file-utils"

  debroot="$WORK/debroot"
  install -d "$debroot/DEBIAN"
  cp -a "$PAYLOAD/usr" "$debroot/"
  cat > "$debroot/DEBIAN/control" <<EOF
Package: helix
Version: $VERSION-$RELEASE
Section: devel
Priority: optional
Architecture: amd64
Maintainer: Helix Project <K8-gh@users.noreply.github.com>
Depends: $depends
Homepage: https://github.com/K8-gh/helix-code
Description: Helix x86-64 programming language and GTK application
 Helix is an experimental programming language for .hlx files, executed by its
 x86-64 NASM runtime. The package includes the native GTK application, runtime,
 desktop menu entry, source-file MIME type, and language documentation.
EOF
  chmod 0644 "$debroot/DEBIAN/control"
  cat > "$debroot/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v update-mime-database >/dev/null 2>&1; then
  update-mime-database /usr/share/mime >/dev/null 2>&1 || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t /usr/share/icons/hicolor >/dev/null 2>&1 || true
fi
exit 0
EOF
  cat > "$debroot/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v update-mime-database >/dev/null 2>&1; then
  update-mime-database /usr/share/mime >/dev/null 2>&1 || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t /usr/share/icons/hicolor >/dev/null 2>&1 || true
fi
exit 0
EOF
  chmod 0755 "$debroot/DEBIAN/postinst" "$debroot/DEBIAN/postrm"
  out="$DIST/helix_${VERSION}-${RELEASE}_amd64.deb"
  dpkg-deb --root-owner-group --build "$debroot" "$out"
  echo "Built $out"
}

build_rpm() {
  command -v rpmbuild >/dev/null 2>&1 || {
    echo 'rpmbuild is required for the RPM package (install the rpm build tools, then retry make rpm).' >&2
    exit 1
  }
  local topdir payload_tar rpm_out host_arch rpmrc strip_tool objdump_tool
  topdir="$WORK/rpmbuild"
  install -d "$topdir/BUILD" "$topdir/BUILDROOT" "$topdir/RPMS" \
    "$topdir/SOURCES" "$topdir/SPECS" "$topdir/SRPMS"
  payload_tar="$topdir/SOURCES/helix-${VERSION}-payload.tar.gz"
  tar -C "$PAYLOAD" -czf "$payload_tar" .
  rpm_out="$DIST/helix-${VERSION}-${RELEASE}.x86_64.rpm"
  host_arch="$(uname -m)"
  if [[ "$host_arch" == aarch64 || "$host_arch" == arm64 ]]; then
    if [[ ! -r /usr/lib/rpm/rpmrc ]]; then
      echo 'Cross-packaging an x86_64 RPM from ARM64 requires the platform rpmrc at /usr/lib/rpm/rpmrc.' >&2
      exit 1
    fi
    strip_tool="$(command -v x86_64-linux-gnu-strip || true)"
    objdump_tool="$(command -v x86_64-linux-gnu-objdump || true)"
    if [[ -z "$strip_tool" || -z "$objdump_tool" ]]; then
      echo 'Cross-packaging an x86_64 RPM from ARM64 requires x86_64-linux-gnu-strip and x86_64-linux-gnu-objdump.' >&2
      exit 1
    fi
    rpmrc="$topdir/rpmrc"
    cp /usr/lib/rpm/rpmrc "$rpmrc"
    printf '\nbuildarch_compat: aarch64: x86_64 noarch\n' >> "$rpmrc"
    rpmbuild --rcfile "$rpmrc" --target=x86_64-linux \
      --define "_topdir $topdir" --define "__strip $strip_tool" \
      --define "__objdump $objdump_tool" -bb "$ROOT/packaging/helix.spec"
  else
    rpmbuild --target=x86_64-linux \
      --define "_topdir $topdir" -bb "$ROOT/packaging/helix.spec"
  fi
  install -m 0644 "$topdir/RPMS/x86_64/helix-${VERSION}-${RELEASE}.x86_64.rpm" "$rpm_out"
  echo "Built $rpm_out"
}

mkdir -p "$DIST"
case "$MODE" in
  deb) build_deb ;;
  rpm) build_rpm ;;
  all) build_deb; build_rpm ;;
esac
