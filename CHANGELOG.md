# Changelog

## 1.1.0

- Add a shaded ASCII BFMASTER banner at REPL startup; keep CLI output clean.
- Add clipboard access in the REPL and CLI, with macOS and optional Linux providers.
- Add session-local history for mouse-free decoding (`decode -l`).
- Add `fortune` with 50 original English anti-fortunes.
- Change the quit help text to `Leave me ? ):`.
- Extend the regression suite to 27 tests, including mocked clipboard round trips.

## 1.0.0

- Replace the menu with a line-oriented REPL and composable encode/decode commands.
- Implement all eight Brainfuck instructions with byte wrapping, bounded memory,
  bracket validation, and an adjustable instruction limit.
- Preserve input bytes during encoding, including UTF-8 and binary data.
- Remove automatic installation and shell configuration changes.
- Document the machine model, command-line examples, installation, and tests.
- Add regression tests for the interpreter, encoder, input/output, and error paths.
