# Helix 0.13.0 — String & Text Input implementation

This note records the String & Text Input roadmap stage introduced in 0.13.0. Version 0.13.1 is a packaging-only patch and adds no language syntax or runtime behavior.

## Language surface

- `text name := "..."` declares a text variable; `=` or `:=` assigns a new quoted value or another text variable.
- `text_append name literal_or_text_variable` appends a literal or text variable to an existing text variable.
- `pulse` prints a text literal or text variable.
- `sense` reads one line into a previously declared text variable. Numeric `sense` for `cell` remains supported.
- `text_length(value)` returns Unicode scalar count; `text_bytes(value)` returns UTF-8 bytes; `text_equal(a, b)` returns numeric 1 or 0 for exact bytewise equality.
- Literal escapes are `\\n`, `\\r`, `\\t`, `\\\\`, `\\\"`, and `\\'`.

## Runtime behavior

The source literal parser and the input reader both validate UTF-8 via `helix_utf8_count`. The validator rejects malformed, truncated, overlong, surrogate, and out-of-range sequences and counts Unicode scalar values. The standalone helper accepts U+0000 in length-delimited data; the Helix string runtime rejects U+0000 because text values are also stored with a trailing NUL terminator for host interoperability.

Each text value is limited to 65,535 UTF-8 bytes. Input accepts LF or CRLF and removes the line terminator, preserves other bytes/spaces, and permits an empty line. EOF before receiving any line is an input error. EOF after bytes have been read finishes the last unterminated line. Text equality compares raw UTF-8 bytes; there is no normalization or grapheme segmentation. `text_length` therefore counts scalar values, not user-perceived grapheme clusters.

Text storage and snapshots are owned by the NASM runtime. Text variables have a separate table from numeric `cell`s, with the existing aggregate 64-variable limit. A name cannot be simultaneously numeric and text. On successful inline test blocks, text names, values, lengths, and scalar counts are restored together with the numeric variable state; external effects remain outside that rollback.

The Linux GTK host sends entered UTF-8 bytes to the same NASM runtime. The Windows runtime/UI cross-compiles, but native Windows text-entry behavior has not been exercised in this environment.

## Verification and scope

`tests/strings.sh` covers string declarations/assignment, append (including self-append), scalar and byte counts, exact equality, combining and precomposed Unicode, escapes, whitespace and CRLF, empty input, EOF, malformed UTF-8, NUL rejection, the 65,535-byte boundary, type errors, source-line diagnostics, and inline-test rollback. `tests/gui_smoke.sh` covers a GTK Unicode text-entry round trip. The stage does not introduce arrays, user-defined functions, floats, exceptions, DNA Architecture, hidden self-modification, or automatic rollback of external effects.
