#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d '/tmp/Helix system-package smoke.XXXXXX')"
trap 'rm -rf "$TMP"' EXIT

LIBDIR="$TMP/usr/libexec/helix"
mkdir -p "$LIBDIR" "$TMP/bin"
install -m 0755 "$ROOT/packaging/helix-system" "$TMP/usr/bin-helix"

cat > "$LIBDIR/helix-linux-x86_64" <<'EOF'
#!/bin/sh
{
  printf 'target=core\n'
  printf 'HELIX_CORE=<%s>\n' "${HELIX_CORE:-}"
  printf '<%s>\n' "$@"
} > "$HELIX_TEST_LOG"
EOF
cat > "$LIBDIR/helix-terminal-linux" <<'EOF'
#!/bin/sh
{
  printf 'target=gui\n'
  printf 'HELIX_CORE=<%s>\n' "${HELIX_CORE:-}"
  printf '<%s>\n' "$@"
} > "$HELIX_TEST_LOG"
EOF
cat > "$TMP/bin/x-terminal-emulator" <<'EOF'
#!/bin/sh
{
  printf 'target=terminal\n'
  printf '<%s>\n' "$@"
} > "$HELIX_TEST_LOG"
EOF
chmod +x "$LIBDIR/helix-linux-x86_64" "$LIBDIR/helix-terminal-linux" "$TMP/bin/x-terminal-emulator"
LAUNCHER="$TMP/usr/bin-helix"
export HELIX_LIBDIR="$LIBDIR"
export HELIX_TEST_LOG="$TMP/launcher.log"
export PATH="$TMP/bin:$PATH"

# Normal app files and the generic console are opened by the GTK host.
printf 'helix app\n' > "$TMP/counter app.hlx"
"$LAUNCHER" "$TMP/counter app.hlx"
grep -Fqx 'target=gui' "$HELIX_TEST_LOG"
grep -Fqx "<$TMP/counter app.hlx>" "$HELIX_TEST_LOG"
grep -Fqx "HELIX_CORE=<$LIBDIR/helix-linux-x86_64>" "$HELIX_TEST_LOG"
printf 'helix console\npulse 1\n' > "$TMP/console.hlx"
"$LAUNCHER" "$TMP/console.hlx"
grep -Fqx 'target=gui' "$HELIX_TEST_LOG"

# The Linux system-console header opens in a terminal emulator from a desktop.
printf 'helix console linux\r\npulse 1\r\n' > "$TMP/linux console.hlx"
"$LAUNCHER" "$TMP/linux console.hlx" </dev/null >"$TMP/launcher.stdout"
grep -Fqx 'target=terminal' "$HELIX_TEST_LOG"
grep -Fqx '<-e>' "$HELIX_TEST_LOG"
grep -Fqx "<$LIBDIR/helix-linux-x86_64>" "$HELIX_TEST_LOG"
grep -Fqx "<$TMP/linux console.hlx>" "$HELIX_TEST_LOG"

# CLI flags bypass GTK.
"$LAUNCHER" --version
grep -Fqx 'target=core' "$HELIX_TEST_LOG"
grep -Fqx '<--version>' "$HELIX_TEST_LOG"

# Validate the system desktop entry and its registered MIME definition.
grep -Fqx 'Exec=helix %f' "$ROOT/packaging/helix-system.desktop"
grep -Fqx 'TryExec=helix' "$ROOT/packaging/helix-system.desktop"
grep -Fqx 'Categories=Development;IDE;' "$ROOT/packaging/helix-system.desktop"
grep -Fqx 'Keywords=Programming;Language;IDE;' "$ROOT/packaging/helix-system.desktop"
grep -Fqx 'MimeType=text/x-helix;' "$ROOT/packaging/helix-system.desktop"
grep -Fqx 'text/x-helix=helix.desktop;' "$ROOT/packaging/helix-mimeapps.list"
grep -Fqx '[Default Applications]' "$ROOT/packaging/helix-mimeapps.list"
grep -Fqx '[Added Associations]' "$ROOT/packaging/helix-mimeapps.list"
python3 - "$ROOT/packaging/helix.xml" <<'PY'
import sys
import xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
ns = {'m': 'http://www.freedesktop.org/standards/shared-mime-info'}
node = root.find('m:mime-type', ns)
assert node is not None and node.attrib['type'] == 'text/x-helix'
assert node.find('m:glob', ns).attrib['pattern'] == '*.hlx'
assert node.find('m:icon', ns).attrib['name'] == 'k8-gh-helix-source'
PY

printf 'Helix system launcher dispatch, .hlx MIME metadata, and Programming menu category: OK\n'
