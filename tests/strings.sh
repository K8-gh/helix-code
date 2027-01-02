#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUNTIME="$(realpath "$1")"
TMP="$(mktemp -d '/tmp/helix-0.13.1-strings.XXXXXX')"
trap 'rm -rf "$TMP"' EXIT

fail() { echo "ERROR: $*" >&2; exit 1; }

cat >"$TMP/basic.hlx" <<'EOF'
helix console
text greeting := "Hello, 世界"
text suffix := " 🌍"
text_append greeting suffix
text clone := greeting
clone = "Hello, 世界 🌍!"
text_append clone "!"
text self := "ab"
text_append self self
pulse greeting
pulse text_length(greeting)
pulse text_bytes(greeting)
pulse clone
pulse text_length(clone)
pulse text_bytes(clone)
pulse text_equal(clone, "Hello, 世界 🌍!!")
pulse text_equal(clone, "Hello, 世界 🌍!")
pulse self
text precomposed := "é"
text decomposed := "é"
pulse text_length(precomposed)
pulse text_bytes(precomposed)
pulse text_length(decomposed)
pulse text_bytes(decomposed)
pulse text_equal(precomposed, decomposed)
EOF
basic="$("$RUNTIME" "$TMP/basic.hlx")"
expected=$'Hello, 世界 🌍\n11\n18\nHello, 世界 🌍!!\n13\n20\n1\n0\nabab\n1\n2\n2\n3\n0'
[[ "$basic" == "$expected" ]] || fail "text assignment/append, UTF-8 counts, or bytewise equality: $basic"

cat >"$TMP/escapes.hlx" <<'EOF'
helix console
text escaped := "backslash=\\ quote=\" apostrophe=\'"
pulse escaped
text lines := "first\nsecond"
pulse lines
pulse text_length(lines)
text empty := ""
pulse text_length(empty)
pulse text_bytes(empty)
EOF
escapes="$("$RUNTIME" "$TMP/escapes.hlx")"
expected=$'backslash=\\ quote=" apostrophe=\'\nfirst\nsecond\n12\n0\n0'
[[ "$escapes" == "$expected" ]] || fail "escape sequence or empty-string behavior: $escapes"

cat >"$TMP/input.hlx" <<'EOF'
helix console
text entered := "seed"
sense entered
pulse entered
pulse text_length(entered)
pulse text_bytes(entered)
EOF
input_output="$(printf '  padded  \r\n' | "$RUNTIME" "$TMP/input.hlx")"
[[ "$input_output" == $'  padded  \n10\n10' ]] || fail "text input whitespace/CRLF round trip: $input_output"

cat >"$TMP/empty-input.hlx" <<'EOF'
helix console
text entered := "seed"
sense entered
pulse text_length(entered)
pulse text_bytes(entered)
EOF
empty_input="$(printf '\n' | "$RUNTIME" "$TMP/empty-input.hlx")"
[[ "$empty_input" == $'0\n0' ]] || fail "empty input line: $empty_input"

if "$RUNTIME" "$TMP/input.hlx" </dev/null >"$TMP/eof.out" 2>&1; then
  fail 'sense text unexpectedly accepted EOF before a line'
fi
grep -Fq 'text input ended before a line was received' "$TMP/eof.out"
grep -Fq 'Helix: line 3:' "$TMP/eof.out"

python3 - "$TMP/input.hlx" "$TMP/invalid-utf8.bin" "$TMP/nul.bin" <<'PY'
from pathlib import Path
import sys
Path(sys.argv[2]).write_bytes(b'\xc0\xaf\n')
Path(sys.argv[3]).write_bytes(b'hello\x00world\n')
PY
if "$RUNTIME" "$TMP/input.hlx" <"$TMP/invalid-utf8.bin" >"$TMP/invalid-utf8.out" 2>&1; then
  fail 'sense text unexpectedly accepted malformed UTF-8'
fi
grep -Fq 'invalid UTF-8 text' "$TMP/invalid-utf8.out"
if "$RUNTIME" "$TMP/input.hlx" <"$TMP/nul.bin" >"$TMP/nul.out" 2>&1; then
  fail 'sense text unexpectedly accepted U+0000'
fi
grep -Fq 'NUL byte' "$TMP/nul.out"

cat >"$TMP/limit.hlx" <<'EOF'
helix console
text value := ""
sense value
pulse text_length(value)
pulse text_bytes(value)
EOF
python3 - "$TMP/limit.in" <<'PY'
from pathlib import Path
import sys
Path(sys.argv[1]).write_bytes(b'a' * 65535 + b'\n')
PY
limit_output="$("$RUNTIME" "$TMP/limit.hlx" <"$TMP/limit.in")"
[[ "$limit_output" == $'65535\n65535' ]] || fail "65,535-byte input boundary: $limit_output"
python3 - "$TMP/limit.in" <<'PY'
from pathlib import Path
import sys
Path(sys.argv[1]).write_bytes(b'a' * 65536 + b'\n')
PY
if "$RUNTIME" "$TMP/limit.hlx" <"$TMP/limit.in" >"$TMP/too-long.out" 2>&1; then
  fail 'sense text unexpectedly accepted 65,536 bytes'
fi
grep -Fq 'text value exceeds 65,535 bytes' "$TMP/too-long.out"

cat >"$TMP/append-limit.hlx" <<'EOF'
helix console
text value := ""
sense value
text_append value "x"
EOF
python3 - "$TMP/limit.in" <<'PY'
from pathlib import Path
import sys
Path(sys.argv[1]).write_bytes(b'a' * 65535 + b'\n')
PY
if "$RUNTIME" "$TMP/append-limit.hlx" <"$TMP/limit.in" >"$TMP/append-limit.out" 2>&1; then
  fail 'text_append unexpectedly exceeded 65,535 bytes'
fi
grep -Fq 'text value exceeds 65,535 bytes' "$TMP/append-limit.out"

python3 - "$TMP/invalid-source.hlx" <<'PY'
from pathlib import Path
import sys
Path(sys.argv[1]).write_bytes(b'helix console\ntext invalid := "\xc0"\n')
PY
if "$RUNTIME" "$TMP/invalid-source.hlx" >"$TMP/invalid-source.out" 2>&1; then
  fail 'source literal unexpectedly accepted malformed UTF-8'
fi
grep -Fq 'Helix: line 2: invalid UTF-8 text' "$TMP/invalid-source.out"

cat >"$TMP/bad-escape.hlx" <<'EOF'
helix console
text invalid := "bad\q"
EOF
if "$RUNTIME" "$TMP/bad-escape.hlx" >"$TMP/bad-escape.out" 2>&1; then
  fail 'unknown text escape unexpectedly succeeded'
fi
grep -Fq 'Helix: line 2: syntax error' "$TMP/bad-escape.out"

cat >"$TMP/type-error.hlx" <<'EOF'
helix console
cell shared := 7
text shared := "not allowed"
EOF
if "$RUNTIME" "$TMP/type-error.hlx" >"$TMP/type-error.out" 2>&1; then
  fail 'numeric/text variable name collision unexpectedly succeeded'
fi
grep -Fq 'type error' "$TMP/type-error.out"

cat >"$TMP/rollback.hlx" <<'EOF'
helix console
text status := "original"
test text_rollback
status = "changed"
text ephemeral := "only in test"
endtest
text ephemeral := "after rollback"
pulse status
pulse ephemeral
EOF
normal_output="$("$RUNTIME" "$TMP/rollback.hlx")"
[[ "$normal_output" == $'original\nafter rollback' ]] || fail "normal execution of text test block: $normal_output"
test_output="$("$RUNTIME" --test "$TMP/rollback.hlx")"
[[ "$(tail -n 2 <<<"$test_output")" == $'original\nafter rollback' ]] || fail "text variables did not roll back after --test: $test_output"
grep -Fq 'Running test: text_rollback' <<<"$test_output"
grep -Fq 'Passed test: text_rollback' <<<"$test_output"

printf 'Helix 0.13.1 strings, UTF-8, text input, byte limits, errors, and test rollback: OK\n'
