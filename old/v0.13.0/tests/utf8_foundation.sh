#!/usr/bin/env bash
set -euo pipefail

TEST_BIN="$(realpath "$1")"
"$TEST_BIN"
printf 'Helix 0.13 UTF-8 foundation primitives: OK\n'
