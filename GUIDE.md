# Helix 0.13.1 language guide and specification

This document describes the syntax and behavior implemented by Helix 0.13.1. Its language surface is unchanged from 0.13.0; 0.13.1 is a packaging-only patch. Helix source files use the `.hlx` extension. The language is executed by Helix's x86-64 NASM runtime. It does not translate `.hlx` programs into Python, C, C++, or another language.

Helix is experimental. Use only the constructs documented here. User-defined functions, arrays, floating-point numbers, exceptions, and a general import system are not part of 0.13.1.

## 1. A first program

Save this as `hello.hlx`:

```helix
helix console
cell answer := 6 * 7
pulse "Hello from Helix."
pulse answer
assert answer == 42
```

The first physical line selects the host. The runtime reads the remaining file one line at a time. A source file must begin with exactly one supported header:

| Header | Host behavior |
| --- | --- |
| `helix console` | Standard Helix runner. |
| `helix console helix` | Explicit name for the standard Helix runner. |
| `helix console windows` | Windows system console; available only in the Windows runtime. |
| `helix console linux` | Linux system terminal; available only in the Linux runtime. |
| `helix app` | Helix graphical app host. |

The Windows and Linux directives are platform-specific. A mismatch is an error. `helix app` selects GUI behavior; the GUI host interprets app declarations and dialogs. The standalone core runtime accepts app metadata but does not create a window by itself.

Run a program with the platform's Helix runner and its `.hlx` path. The runtime also accepts `--help`, `--version`, and `--test program.hlx`.

## 2. Source lines, names, and comments

Helix source is UTF-8 without a byte-order mark. It uses one statement per physical source line. Blank lines are ignored. Indentation is optional and used only to make blocks easier to read. Keywords and identifiers are case-sensitive.

An identifier starts with an ASCII letter or `_`. Remaining characters may be ASCII letters, digits, or `_`. Identifiers can be at most 31 characters long. A name refers to one value type: it cannot be both a `cell` and a `text` variable. The runtime supports up to 64 variables in total.

A comment starts with `#` after optional leading spaces or tabs and continues to the end of that line. Inline comments after a statement are not supported.

Parser and runtime diagnostics identify the 1-based physical source line, as in `Helix: line 12: unknown variable`. The line number refers to the source file, not to how many times a loop has run.

## 3. Integer cells and assignment

A `cell` stores a signed 64-bit integer. Declare one with `cell name := expression`:

```helix
cell width := 8
cell height := 5
cell area := width * height
```

Assign to an existing variable with either `=` or `:=`:

```helix
area = area + 2
area := area + 2
```

A numeric assignment to a name that has not been declared creates a `cell`, but explicit declarations make programs easier to read. A text variable must be declared with `text` before assignment or input. A name already used by the other type cannot be redeclared.

Integer literals are decimal. Unary minus is supported, including the signed 64-bit minimum value. Parentheses group expressions. Operators are evaluated with this precedence:

| Precedence | Operators |
| --- | --- |
| Higher | Unary `-`; parentheses. |
| Middle | `*`, `/`, `%`, evaluated left to right. |
| Lower | `+`, `-`, evaluated left to right. |

Division and remainder use integer arithmetic and truncate division toward zero. A zero divisor is an error. Integer literals outside the signed 64-bit range, invalid division, and some built-in argument ranges produce errors. Ordinary addition, subtraction, and multiplication use the runtime's 64-bit integer representation; do not rely on overflow behavior.

Conditions may compare two integer expressions with `==`, `!=`, `<`, `<=`, `>`, or `>=`. A numeric expression may also be used directly as a condition: zero is false and any nonzero value is true. `true` and `false` are integer values `1` and `0`. Comparisons are available in conditions, not as general infix expressions. Use the `logical_*` built-ins when a numeric logical result is needed.

## 4. Text values and UTF-8

A `text` variable contains a valid UTF-8 string. Declare it with a single- or double-quoted value, then assign another quoted value or an existing text variable:

```helix
text greeting := "Hello, "
text name := "Mira"
text_append greeting name
pulse greeting

greeting = "Welcome, "
greeting := name
```

`text_append target value` adds a quoted literal or an existing text variable to an existing text target. It can append a variable to itself. It does not create a missing target.

Text literals support these escapes: `\n`, `\r`, `\t`, `\\`, `\"`, and `\'`. A literal cannot span source lines. Unknown escapes are syntax errors. U+0000 is not allowed. Each text value is limited to 65,535 UTF-8 bytes. Invalid UTF-8 is rejected.

Three text-related built-ins return integer values:

| Built-in | Result |
| --- | --- |
| `text_length(value)` | Number of Unicode scalar values. Combining marks and emoji sequences are counted as separate scalars where encoded separately. |
| `text_bytes(value)` | Number of UTF-8 bytes. |
| `text_equal(a, b)` | `1` when the UTF-8 byte sequences match exactly, otherwise `0`. No Unicode normalization is performed. |

These built-ins accept a quoted literal or an existing text variable as each text argument. Text is not a numeric expression and cannot be added with `+`.

## 5. Output and input

`pulse` prints one quoted text literal, a text variable, or an integer expression, followed by a line ending:

```helix
pulse "Enter an integer:"
sense amount
pulse amount * amount

text word := "hello"
pulse word
```

`sense name` reads input into a variable. For numeric input, it reads a signed whole number into a `cell`; if the name is new, it becomes a numeric cell. Accepted numeric input may have a leading sign and surrounding whitespace. Other characters or a value outside the signed 64-bit range cause an error.

For text input, first declare the target as `text`. `sense` then reads one UTF-8 line, preserves spaces in the line, and removes its line ending. LF and CRLF are accepted; a CR line ending is also accepted. An empty line is an empty string. End-of-file before any line is received, a NUL byte, invalid UTF-8, or input beyond 65,535 bytes is an error.

In the graphical app host, numeric `sense` input uses the host's input field or a button event. Text input uses the host's text-input path. GUI details depend on the native Windows or Linux host.

## 6. Conditions and control flow

An `if` block may have one optional `else`. Close it with `end`:

```helix
if score >= 60
    pulse "passed"
else
    pulse "try again"
end
```

A `while` block repeats while its condition is true:

```helix
cell count := 1
while count <= 3
    pulse count
    count := count + 1
end
```

A `for` header has an integer initializer, a condition, and an update assignment separated by semicolons:

```helix
cell sum := 0
for i := 1; i <= 5; i := i + 1
    sum := sum + i
end
pulse sum
```

The initializer runs once. Helix checks the condition before the first iteration. After a completed body, it runs the update and checks the condition again. If the initial condition is false, the body and update do not run.

`break` exits the nearest active `while` or `for`. `continue` starts the next iteration of the nearest loop. In a `for` loop, `continue` still runs the update clause. These statements take no arguments. Blocks can be nested; the runtime allows up to 64 nested control blocks.

`assert condition` checks a condition and continues when it is true. A failed assertion prints a source-line diagnostic and exits with status 1:

```helix
assert sum == 15
```

## 7. Inline test blocks

A named test block is written at the top level:

```helix
cell score := 93
test score_bounds
    assert score >= 0
    assert score <= 100
endtest
```

Normal execution skips the block. Run `helix --test program.hlx` to run the program with test blocks enabled. In test mode, Helix prints the test name, runs its statements, and restores the variable table after a successful block. A failed assertion exits with status 1. `--test` reports an error if the file contains no test blocks.

Test blocks cannot be nested or placed inside control-flow blocks. In test mode, a test block cannot use file operations (`spawn`, `append`, `read`, `remove`), `sense`, app declarations, dialogs, `llm`, or external language bridges. Test mode is not a sandbox and does not reverse side effects from ordinary code that ran outside a test block.

## 8. Numeric built-ins

Built-ins are called inside integer expressions. Names and arities are fixed; Helix 0.13.1 does not support user-defined functions. An argument is an integer expression unless it is a text argument listed in the text section.

| Built-ins | Signatures and purpose |
| --- | --- |
| Basic arithmetic | `abs(x)`, `sign(x)`, `min(a, b)`, `max(a, b)`, `clamp(x, low, high)`, `pow(base, exponent)`, `mod(a, b)`, `gcd(a, b)`, `lcm(a, b)`, `sqrt(x)`, `factorial(x)`, `fibonacci(index)` |
| Number properties | `is_even(x)`, `is_odd(x)`, `is_prime(x)`, `is_zero(x)`, `is_positive(x)`, `is_negative(x)`, `is_power_of_two(x)`, `is_perfect_square(x)` |
| Logic and bits | `logical_not(x)`, `logical_and(a, b)`, `logical_or(a, b)`, `logical_xor(a, b)`, `bit_and(a, b)`, `bit_or(a, b)`, `bit_xor(a, b)`, `bit_not(x)`, `shift_left(x, bits)`, `shift_right(x, bits)`, `popcount(x)` |
| Digits and sequences | `digit_sum(x)`, `reverse_digits(x)`, `is_palindrome(x)`, `digit_count(x)`, `distance(a, b)`, `average(a, b)`, `ceil_div(a, b)`, `midpoint(a, b)`, `max3(a, b, c)`, `min3(a, b, c)`, `sum3(a, b, c)`, `product3(a, b, c)`, `clamp01(x)`, `square(x)`, `cube(x)`, `triangular(x)`, `choose(n, k)`, `divisor_count(x)`, `floor_log2(x)` |
| Text | `text_length(value)`, `text_bytes(value)`, `text_equal(a, b)` |
| System and process | `cpu_count()`, `memory_total_mb()`, `memory_available_mb()`, `gpu_count()`, `limit_cpu(count)`, `limit_memory_mb(megabytes)`, `file_exists(path)` |
| Time and random | `random(low, high)`, `time_ms()`, `sleep_ms(milliseconds)` |

Boolean-like built-ins return `1` or `0`. `random(low, high)` includes both endpoints. `time_ms()` returns milliseconds from a platform clock. `sleep_ms(x)` pauses the process.

Some functions reject values outside their implemented range. `sqrt` accepts nonnegative values. `pow` accepts exponents from 0 through 63. `factorial` accepts 0 through 20, and `fibonacci` accepts indices 0 through 92. Bit-shift counts must be 0 through 63. `is_prime` and `divisor_count` accept values no greater than 1,000,000,000,000; `divisor_count` also requires a positive value. `floor_log2` requires a positive value. `choose(n, k)` requires `0 <= k <= n <= 60`. Invalid arity, division by zero, or a rejected argument produces a runtime error.

`cpu_count()` reports the CPU count available to the process. `memory_total_mb()` and `memory_available_mb()` report operating-system memory values in mebibytes. `gpu_count()` enumerates display/GPU adapters; it does not provide GPU compute or VRAM access. `file_exists(path)` returns `1` when the path exists and `0` otherwise.

`limit_cpu(count)` requests a CPU affinity limit. The accepted range is 1–64 on Windows and 1–1024 on Linux. `limit_memory_mb(megabytes)` requests a process memory limit from 32 through 1,048,576 MB. These calls return `1` on success and `0` when the operating system refuses the request. They are opt-in. Without them, resource scheduling and memory limits remain under operating-system control. Platform policies can affect whether a request succeeds.

## 9. File operations

File statements use paths relative to the process working directory unless an absolute path is given:

```helix
spawn dir "logs" .
spawn file "run.txt" "logs" "started\n"
append file "logs/run.txt" "finished\n"
read file "logs/run.txt"
remove file "logs/run.txt"
```

The supported forms are:

| Statement | Behavior |
| --- | --- |
| `spawn dir NAME PARENT` | Creates a directory named `NAME` inside `PARENT`. |
| `spawn file NAME PARENT CONTENT` | Creates a new file. It refuses to overwrite an existing file. |
| `append file PATH CONTENT` | Appends content to a file. |
| `read file PATH` | Prints a file's contents. |
| `remove file PATH` | Deletes a file. |

Arguments may be quoted when they contain spaces. `spawn` and `append` content accept the escapes `\n`, `\r`, `\t`, `\\`, `\"`, and `\'`. Quoted or unquoted file-operation arguments support numeric cell placeholders in the form `{cell_name}`. The value is formatted as a signed decimal integer. These braces are not general string interpolation.

For both `spawn` forms, `NAME` is one path component. It cannot contain `/` or `\\` and cannot be `.` or `..`.

File operations use the current user's permissions and are not sandboxed. `remove file` is destructive. Filesystem errors are reported with the source line.

## 10. Native graphical apps and dialogs

An app source begins with `helix app`. Optional metadata lines declare a title, size, buttons, or a numeric input field before ordinary program logic:

```helix
helix app
app title "Counter"
app size 700 480
app button 1 "Add"
app button 2 "Reset"
app input
```

The GUI host supports a title, a fixed window size, up to six buttons with unique numeric IDs from 1 through 9999, and a numeric input field. `app input` explicitly keeps the numeric field when buttons are declared. A button click sends its ID to the next `sense` statement. The GUI API does not include custom drawing, arbitrary layouts, general widgets, or free-form mouse events.

A complete button example:

```helix
helix app
app title "Counter"
app size 700 480
app button 1 "Add"
app button 2 "Reset"
cell count := 0
cell event := 0
while true
    sense event
    if event == 1
        count := count + 1
    else
        if event == 2
            count := 0
        end
    end
    pulse count
end
```

Dialogs are statements, not expressions:

```helix
helix app
dialog "Saved" "The file is ready."
cell accepted := 0
dialog accepted "Continue?" "Do you want to continue?"
if accepted == 1
    pulse "Yes"
end
```

`dialog title message` displays an OK information dialog. `dialog result_cell title message` displays a Yes/No dialog and stores `1` for Yes or `0` for No in an existing numeric cell. Dialogs require the graphical Helix app host. In a console-only run, Helix prints a warning and stores `0` for a result dialog rather than opening a window.

## 11. Helix and external bridges

`bridge helix path` starts another `.hlx` program as a child process:

```helix
bridge helix "modules/report.hlx"
```

The child file needs its own valid header. It uses the same Helix runtime, but runs as a separate process and does not share variables with the caller. Relative paths are based on the process working directory. The GUI runner uses the selected main file's directory as its working directory.

Other bridge forms are:

```helix
bridge html "web/index.html"
bridge css "web/style.css"
bridge js "scripts/task.js"
bridge python "scripts/bot.py"
bridge c "native/hello.c"
bridge cpp "native/hello.cpp"
```

HTML and CSS files open through the operating system's file association. JavaScript uses installed Node.js. Python uses `python3` on Linux or `python.exe` on Windows. C and C++ use installed system compilers and a temporary executable. Helix does not download or bundle these tools. The external program runs with the current user's permissions. Bridges are explicit process integrations, not in-process language support or a security sandbox.

## 12. Local GGUF inference

The `llm` statement calls an installed llama.cpp command-line program with an existing local GGUF model:

```helix
llm "models/instruct.Q4_K_M.gguf" "Summarize this sentence." 128
```

The final token limit is optional. It defaults to 128 and must be from 1 through 8192. Helix tries `llama-cli` and then `llama cli`; Windows accepts the corresponding `.exe` programs. The model and llama.cpp must already be installed. Helix does not download either one, configure GPU offload, or store generated text in a Helix variable. Generated output is streamed by the external process. See [GGUF Models in Helix](docs/GGUF.md).

## 13. Limits and unsupported language features

Helix 0.13.1 supports integer cells, UTF-8 text, control flow, assertions, top-level tests, file statements, a small native GUI interface, process bridges, and the built-ins listed above. The runtime supports at most 64 variables and 64 nested control blocks.

The language has no user-defined functions, arrays or collections, floating-point values, exceptions, classes, general imports, or in-process Python API. Text length counts Unicode scalar values rather than grapheme clusters. Text equality compares bytes and does not normalize Unicode. GPU enumeration is informational; it does not expose GPU execution or VRAM management.

## 14. Examples

The repository's `examples/` directory contains runnable `.hlx` programs for output and arithmetic, text input, a numeric app window, buttons, filesystem operations, local GGUF inference, and a Telegram bot bridge. The GGUF example requires an existing model and llama.cpp. The Telegram example requires the separately installed Python bridge and a token in `HELIX_TELEGRAM_TOKEN`.
