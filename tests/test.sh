#!/usr/bin/env bash
# Regression tests.  Run from any working directory.

set -eu
export LC_ALL=C
# Never let tests inherit interactive input or a custom execution limit.
exec </dev/null
unset BFMASTER_MAX_STEPS

root=$(cd "$(dirname "$0")/.." && pwd)
bf="$root/bfmaster.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

n=0
name=
begin()
{
    name=$1
    printf '# %s\n' "$name" >&2
}

pass()
{
    n=$((n + 1))
    printf 'ok %d - %s\n' "$n" "$name"
}

check()
{
    local expected=$1 actual=$2
    if [[ $expected != "$actual" ]]; then
        printf 'not ok - expected %q, got %q\n' "$expected" "$actual" >&2
        exit 1
    fi
    pass
}

reject()
{
    if "$bf" decode "$1" >"$tmp/out" 2>"$tmp/err"; then
        printf 'not ok - accepted invalid program: %q\n' "$1" >&2
        exit 1
    fi
    grep -F "$2" "$tmp/err" >/dev/null
    pass
}

begin 'version'
check 'bfmaster 1.1.0' "$("$bf" --version)"
begin 'hello world'
check Hello "$("$bf" decode '++++++++++[>+++++++>++++++++++>+++>+<<<<-]>++.>+.+++++++..+++.')"
begin 'ignore non-instructions'
check H "$("$bf" decode 'words: ++++++++[>+++++++++<-]>.')"
begin 'encode/decode round trip'
check text "$("$bf" decode "$("$bf" encode text)")"
begin 'UTF-8 round trip'
check 'Olá, mundo! 🐚' "$("$bf" decode "$("$bf" encode 'Olá, mundo! 🐚')")"
begin 'stdin and EOF'
check Ada "$(printf Ada | "$bf" decode ',[.,]')"
begin 'zero-cell loop'
check '' "$("$bf" decode '[]')"
begin 'nested loops'
check 4 "$("$bf" decode '++[>++[>+<-]<-]>>++++++++++++++++++++++++++++++++++++++++++++++++.' )"

# Cover every byte, including NUL, CR, LF, and 255.
begin 'all 256 byte values'
for ((i = 0; i < 256; i++)); do
    printf -v oct '%03o' "$i"
    printf '%b' "\\0$oct"
done >"$tmp/bytes"
"$bf" encode <"$tmp/bytes" >"$tmp/program.bf"
"$bf" decode -f "$tmp/program.bf" >"$tmp/decoded"
cmp "$tmp/bytes" "$tmp/decoded"
pass

begin 'wrapping arithmetic and EOF'
printf '\377\000\000' >"$tmp/expected"
"$bf" decode '-.+.,.' </dev/null >"$tmp/out"
cmp "$tmp/expected" "$tmp/out"
pass

begin 'binary input'
printf ',.,.,.' >"$tmp/input.bf"
printf '\000\377\012' >"$tmp/expected"
"$bf" decode -f "$tmp/input.bf" <"$tmp/expected" >"$tmp/out"
cmp "$tmp/expected" "$tmp/out"
pass

begin 'unmatched opening bracket'
reject '[' 'unmatched ['
begin 'unmatched closing bracket'
reject ']' 'unmatched ]'
begin 'validate before execution'
reject '.[' 'unmatched ['
[[ ! -s "$tmp/out" ]]
begin 'pointer underflow'
reject '<' 'data pointer underflow'
begin 'pointer overflow'
# Walk the tape with a short loop instead of scanning 30,000 characters.
reject '+[>+]' 'data pointer overflow'

begin 'execution limit'
if BFMASTER_MAX_STEPS=10 "$bf" decode '+[]' 2>"$tmp/err"; then
    printf 'not ok - execution limit\n' >&2
    exit 1
fi
grep -F 'execution limit exceeded' "$tmp/err" >/dev/null
pass

begin 'invalid execution limit'
if BFMASTER_MAX_STEPS=invalid "$bf" decode '' 2>"$tmp/err"; then
    printf 'not ok - invalid execution limit\n' >&2
    exit 1
fi
grep -F 'invalid BFMASTER_MAX_STEPS' "$tmp/err" >/dev/null
pass

begin 'interactive decode'
printf 'decode ++++++++[>+++++++++<-]>.\nquit\n' | "$bf" repl >"$tmp/out" 2>"$tmp/err"
check H "$(cat "$tmp/out")"
begin 'interactive prompt'
grep -F 'bf> ' "$tmp/err" >/dev/null
pass


begin 'REPL banner and help'
printf 'help\nquit\n' | "$bf" repl >"$tmp/out" 2>"$tmp/err"
[[ ! -s "$tmp/out" ]]
grep -F '######' "$tmp/err" >/dev/null
grep -F 'bfmaster 1.1.0 | brainfuck interpreter / encoder' "$tmp/err" >/dev/null
grep -F 'Leave me ? ):' "$tmp/err" >/dev/null
grep -F 'decode -c' "$tmp/err" >/dev/null
pass

begin 'empty session history'
printf 'copy\ndecode -l\nquit\n' | "$bf" repl >"$tmp/out" 2>"$tmp/err"
grep -F 'nothing to copy' "$tmp/err" >/dev/null
grep -F 'nothing to decode' "$tmp/err" >/dev/null
pass

# Test against fake macOS clipboard commands; never touch a real clipboard.
mkdir "$tmp/bin"
cat >"$tmp/bin/pbcopy" <<'MOCK'
#!/usr/bin/env bash
cat >"$BFMASTER_TEST_CLIPBOARD"
MOCK
cat >"$tmp/bin/pbpaste" <<'MOCK'
#!/usr/bin/env bash
cat "$BFMASTER_TEST_CLIPBOARD"
MOCK
chmod +x "$tmp/bin/pbcopy" "$tmp/bin/pbpaste"
export PATH="$tmp/bin:$PATH"
export BFMASTER_TEST_CLIPBOARD="$tmp/clipboard"

begin 'CLI clipboard round trip'
"$bf" encode 'Fire, walk with me' | "$bf" copy
check 'Fire, walk with me' "$("$bf" decode -c)"

begin 'REPL copy and clipboard decode'
program=$("$bf" encode 'Fire, walk with me')
printf 'encode Fire, walk with me\ncopy\ndecode -c\nquit\n' | "$bf" repl >"$tmp/out" 2>"$tmp/err"
check "$program"$'\n''Fire, walk with me' "$(cat "$tmp/out")"
[[ $(cat "$BFMASTER_TEST_CLIPBOARD") == "$program" ]]
grep -F 'bytes to clipboard' "$tmp/err" >/dev/null

begin 'REPL last encoding (no clipboard)'
printf 'encode Fire, walk with me\ndecode -l\nquit\n' | "$bf" repl >"$tmp/out" 2>"$tmp/err"
check "$program"$'\n''Fire, walk with me' "$(cat "$tmp/out")"

begin 'fortune (CLI)'
quote=$("$bf" fortune)
[[ -n $quote && $quote != *$'\n'* ]]
grep -F "'$quote'" "$bf" >/dev/null
pass

begin 'fortune (REPL)'
printf 'fortune\nquit\n' | "$bf" repl >"$tmp/out" 2>"$tmp/err"
quote=$(cat "$tmp/out")
[[ -n $quote && $quote != *$'\n'* ]]
grep -F "'$quote'" "$bf" >/dev/null
pass

printf 'ok - %s tests\n' "$n"
