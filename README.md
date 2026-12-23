# bfmaster

A small, byte-oriented Brainfuck interpreter and encoder written in Bash.

Line-oriented REPL, composable command-line interface, and no automatic
configuration changes.

```
$ ./bfmaster.sh
######    ########  ##      ##    ####      ######  ########  ########  ######
##....##  ##....... ####  ####. ## ...##  ## ......  .####... ##....... ##....##
##.   ##. ##.       ##..## .##. ##.   ##. ##.         ####.   ##.       ##.   ##
###### .. ######    ##.  .. ##. ########.  .####      ####.   ######    ###### .
##....##  ##.....   ##.     ##. ##....##.    ...##    ####.   ##.....   ##..##.
##.   ##. ##.       ##.     ##. ##.   ##.       ##.   ####.   ##.       ##.  .##
###### .. ##.       ##.     ##. ##.   ##. ###### ..   ####.   ########  ##.   ##
 ......    ..        ..      ..  ..    ..  ......      ....    ........  ..    .

bfmaster 1.1.0 | brainfuck interpreter / encoder
type help for commands.
bf> help
encode [text]       text -> brainfuck
decode [program]    brainfuck -> output
decode -c           execute code from clipboard
decode -l           execute last encoded program
copy                copy last encoded program
fortune             open an unhelpful fortune cookie
help                list commands
quit                Leave me ? ):
bf> encode Hi
++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++.+++++++++++++++++++++++++++++++++.
bf> copy
copied 107 bytes to clipboard.
bf> decode -c
Hi
bf> quit
```

## Install

Requires Bash 3.2 or later and standard Unix utilities (`od`, `cat`).
Designed for macOS and Linux. The core has no third-party runtime
dependencies and requires no root privileges. The script uses Bash extensions; it is not POSIX sh.

```sh
git clone https://github.com/ahapnttep/bfmaster.git
cd bfmaster
./bfmaster.sh --help
./bfmaster.sh --version
```

To invoke it from any directory, install a copy under your home directory:

```sh
mkdir -p "$HOME/.local/bin"
install -m 755 bfmaster.sh "$HOME/.local/bin/bfmaster"
```

If necessary, add the following line to your shell configuration
(`~/.zshrc` for Zsh, `~/.bashrc` for interactive Bash):

```sh
export PATH="$HOME/.local/bin:$PATH"
```

Reload the appropriate configuration or open a new terminal. The script never
installs itself or modifies shell configuration. Re-run `install` after updating
the repository.

## Usage

```text
bfmaster [command [operand]]

    encode [text]       emit brainfuck for text (or stdin)
    decode [program]    execute brainfuck (or read source from stdin)
    decode -f file      execute a file; read program input from stdin
    decode -c           execute code from clipboard
    copy                copy stdin to the system clipboard
    fortune             print an unhelpful fortune
    repl                enter interactive mode (default)
    -h, --help          show usage
    -V, --version       show version
```

Without installation, substitute `./bfmaster.sh` for `bfmaster`.

### Encode

Translate a string into Brainfuck that prints the same bytes.

```sh
bfmaster encode 'Hello'
printf '%s\n' 'Hello, world!' | bfmaster encode > hello.bf
bfmaster encode 'Olá, mundo!' | bfmaster decode
```

The encoder uses one cell and selects the shorter increment/decrement path
through the 8-bit value space. It preserves the input byte sequence, including
UTF-8 and binary data supplied through stdin. The emitted program ends with a
formatting newline; the input itself is not modified.

### Decode

Execute a Brainfuck program and write its output to stdout.

```sh
bfmaster decode '++++++++++[>+++++++>++++++++++>+++>+<<<<-]>++.>+.+++++++..+++.'
# Hello (without a trailing newline)

bfmaster decode -f hello.bf
bfmaster decode < hello.bf
```

To supply input for the `,` instruction:

```sh
printf 'Ada' | bfmaster decode ',[.,]'
# Ada

printf ',[.,]' > echo.bf
printf 'Ada' | bfmaster decode -f echo.bf
```

Input is buffered from stdin on the first `,` and must end at EOF.
If stdin supplies the program itself, input instructions receive EOF.
Use a program argument or `-f` when the program needs separate input.

"Decode" means *execute*, not reverse compilation: a Brainfuck program can
perform arbitrary computation and need not produce text.

### Interactive mode

Run `bfmaster` or `bfmaster repl`. Enter `encode text` or `decode program`
directly at the prompt. Without an operand, bfmaster asks for a single line.
Programs containing `,` also prompt for input. Use `quit` or Ctrl-D to exit.

The CLI writes decoded bytes without an added newline. The REPL adds one
for readability. The banner and prompts are written to stderr, so
non-interactive commands keep stdout clean.

### Clipboard

Inside the REPL, `copy` copies the most recent encoding to the system
clipboard. `decode -c` (or `decode --clipboard`) executes the clipboard
contents. The clipboard is changed only when explicitly requested.

```text
bf> encode Fire, walk with me
[encoded program]
bf> copy
copied 691 bytes to clipboard.
bf> decode -c
Fire, walk with me
bf> decode -l
Fire, walk with me
```

Use `decode -l` (or `decode --last`) to execute the last encoding directly,
without requiring a clipboard provider. The saved encoding lasts only for
the current REPL session.

Outside the REPL:

```sh
bfmaster encode 'Fire, walk with me' | bfmaster copy
bfmaster decode -c
```

The clipboard commands use native macOS `pbcopy` and `pbpaste`.
On Linux, optional providers are `wl-copy`/`wl-paste` (Wayland),
`xclip` or `xsel` (X11). A graphical clipboard session and an installed
provider are required; the interpreter and encoder otherwise work without
them.

### Fortune

An offline, original collection of 50 English anti-fortunes, inspired by
the Unix [fortune command](https://github.com/shlomif/fortune-mod).
No external fortune database or network access is required.

```text
bf> fortune
The universe has received your request. It declined to respond.
```

Or run `bfmaster fortune` from the shell.

## Machine

Brainfuck has eight instructions:

| Op | Effect |
| --- | --- |
| `>` | Advance the data pointer. |
| `<` | Move the data pointer back. |
| `+` | Increment the current cell. |
| `-` | Decrement the current cell. |
| `.` | Write the current cell as a byte. |
| `,` | Read one byte into the current cell. |
| `[` | Jump past the matching `]` if the current cell is zero. |
| `]` | Jump back to the matching `[` if the current cell is nonzero. |

- 30,000 zero-initialized cells; pointer starts at cell 0.
- Unsigned 8-bit arithmetic, wrapping at 0 and 255.
- Non-instruction characters are ignored.
- Brackets must balance; a jump table is built before execution.
- Tape storage is sparse; unset cells are zero.
- Pointer movement outside the tape is an error.
- EOF sets the current cell to zero.
- Default instruction limit: 1,000,000.

Set a different instruction limit for long-running programs:

```sh
BFMASTER_MAX_STEPS=5000000 bfmaster decode -f program.bf
```

Set the limit to `0` to disable it. Only run trusted programs with that setting.
Programs may emit control bytes; redirect unfamiliar output to a file rather
than directly to a terminal.

## Implementation

The interpreter validates brackets and caches the program length before
executing instructions. Loop jumps use an indexed jump table instead of
scanning the source on each iteration. Memory is allocated on demand.

The encoder emits a single-cell program using the shortest signed step
between successive 8-bit values. Output is written directly to stdout,
including NUL bytes, without passing it through shell command substitution.

## Tests

From the repository root:

```sh
bash -n bfmaster.sh
bash -n tests/test.sh
bash tests/test.sh
```

The regression suite reports each test before running it, followed by its
result. A successful run reports 27 tests, for example:

```text
# version
ok 1 - version
...
# pointer overflow
ok 16 - pointer overflow
...
ok 24 - REPL copy and clipboard decode
...
ok 27 - fortune (REPL)
ok - 27 tests
```

Coverage includes nested loops, bracket validation, both tape boundaries,
all 256 byte values, UTF-8 round trips, stdin and EOF, execution limits,
and the interactive prompt. Clipboard tests use mock providers and do not
modify your actual clipboard. The fortune command is also tested.

The suite runs with stdin disconnected unless a test supplies its own input,
and resets inherited instruction-limit overrides. The overflow test uses a
compact loop (`+[>+]`) rather than a 30,000-character program.

For troubleshooting:

```sh
time bash tests/test.sh
bash --version
```

If a test stalls, interrupt it with Ctrl-C and note the last test name.

## Version

```sh
bfmaster --version
# bfmaster 1.1.0
```

See [CHANGELOG.md](CHANGELOG.md) for release changes.

## License

[WTFPL v2](LICENSE).
