#!/usr/bin/env bash
# bfmaster - brainfuck interpreter and byte encoder
# SPDX-License-Identifier: WTFPL
#
# Bash 3.2+.  Keep stdin for data, stdout for results, stderr for diagnostics.

export LC_ALL=C

VERSION=1.0.0
TAPE_SIZE=30000
DEFAULT_MAX_STEPS=1000000

die()
{
    printf 'bfmaster: %s\n' "$*" >&2
    return 1
}

usage()
{
    cat <<'HELP'
usage: bfmaster [command [operand]]

    encode [text]       emit brainfuck for text (or stdin)
    decode [program]    execute brainfuck (or read source from stdin)
    decode -f file      execute a file; read program input from stdin
    repl                enter interactive mode (default)
    -h, --help          show this message
    -V, --version       show version

BFMASTER_MAX_STEPS sets the execution limit (default: 1000000; 0: unlimited).
HELP
}

# Use one cell.  Walk the shortest path around the 8-bit value space.
# od supplies decimal bytes, including NUL and non-ASCII input.
encode()
{
    local bytes byte prev=0 delta run
    bytes=$(od -An -v -tu1) || return 1

    for byte in $bytes; do
        delta=$(( (byte - prev + 384) % 256 - 128 ))

        if (( delta > 0 )); then
            printf -v run '%*s' "$delta" ''
            printf '%s' "${run// /+}"
        elif (( delta < 0 )); then
            printf -v run '%*s' "$((-delta))" ''
            printf '%s' "${run// /-}"
        fi

        printf '.'
        prev=$byte
    done
    printf '\n'
}

# Validate brackets before execution; the jump table makes loops O(1).
# The tape is sparse: an unset cell is zero.
decode()
{
    local code=$1 pc op depth=0 open ptr=0 cell oct
    local code_len=${#code}
    local steps=0 limit=${BFMASTER_MAX_STEPS-$DEFAULT_MAX_STEPS}
    local bytes input_loaded=0 input_pos=0
    local -a tape jump stack input
    tape=()
    jump=()
    stack=()
    input=()

    if [[ ! $limit =~ ^(0|[1-9][0-9]{0,8})$ ]]; then
        die 'invalid BFMASTER_MAX_STEPS (expected 0..999999999)'
        return 1
    fi

    for ((pc = 0; pc < code_len; pc++)); do
        case ${code:pc:1} in
            '[')
                stack[depth]=$pc
                ((depth++))
                ;;
            ']')
                if (( depth == 0 )); then
                    die "unmatched ] at byte $((pc + 1))"
                    return 1
                fi
                ((depth--))
                open=${stack[depth]}
                jump[open]=$pc
                jump[pc]=$open
                ;;
        esac
    done

    if (( depth != 0 )); then
        die "unmatched [ at byte $((stack[depth-1] + 1))"
        return 1
    fi

    # Ignore bytes outside the eight-instruction alphabet.
    for ((pc = 0; pc < code_len; pc++)); do
        op=${code:pc:1}
        case $op in '>'|'<'|'+'|'-'|'.'|','|'['|']') ;; *) continue ;; esac

        ((steps++))
        if (( limit && steps > limit )); then
            die "execution limit exceeded ($limit instructions)"
            return 1
        fi

        cell=${tape[ptr]:-0}
        case $op in
            '>')
                if (( ptr == TAPE_SIZE - 1 )); then
                    die 'data pointer overflow'
                    return 1
                fi
                ((ptr++))
                ;;
            '<')
                if (( ptr == 0 )); then
                    die 'data pointer underflow'
                    return 1
                fi
                ((ptr--))
                ;;
            '+') tape[ptr]=$(( (cell + 1) & 255 )) ;;
            '-') tape[ptr]=$(( (cell - 1) & 255 )) ;;
            '.')
                # Print bytes directly; command substitution loses NUL.
                printf -v oct '%03o' "$cell"
                printf '%b' "\\0$oct"
                ;;
            ',')
                # Buffer stdin on first input instruction.  EOF reads as zero.
                if (( ! input_loaded )); then
                    bytes=$(od -An -v -tu1) || return 1
                    # od emits only decimal numbers separated by whitespace.
                    input=( $bytes )
                    input_loaded=1
                fi
                tape[ptr]=${input[input_pos]:-0}
                ((input_pos++))
                ;;
            '[') if (( cell == 0 )); then pc=${jump[pc]}; fi ;;
            ']') if (( cell != 0 )); then pc=${jump[pc]}; fi ;;
        esac
    done
    return 0
}

repl_help()
{
    printf '%s\n' \
        'encode [text]       text -> brainfuck' \
        'decode [program]    brainfuck -> output' \
        'help                list commands' \
        'quit                leave the session' >&2
}

# A line-oriented session: no screen clearing, colours, or shell rc writes.
repl()
{
    local line cmd arg data
    printf 'bfmaster %s\ntype help for commands.\n' "$VERSION" >&2

    while printf 'bf> ' >&2; IFS= read -r line; do
        cmd=${line%% *}
        arg=
        [[ $line == *' '* ]] && arg=${line#* }

        case $cmd in
            encode)
                if [[ $line == encode ]]; then
                    printf 'text> ' >&2
                    IFS= read -r arg || break
                fi
                printf '%s' "$arg" | encode
                ;;
            decode)
                if [[ $line == decode ]]; then
                    printf 'code> ' >&2
                    IFS= read -r arg || break
                fi
                data=
                if [[ $arg == *,* ]]; then
                    printf 'input> ' >&2
                    IFS= read -r data || break
                fi
                printf '%s' "$data" | decode "$arg"
                printf '\n'
                ;;
            help|'?') repl_help ;;
            quit|exit|q) break ;;
            '') ;;
            *) die "unknown command: $cmd (try help)" ;;
        esac
    done
    return 0
}

main()
{
    case ${1:-repl} in
        -h|--help) usage ;;
        -V|--version) printf 'bfmaster %s\n' "$VERSION" ;;
        encode)
            shift
            case $# in
                0) encode ;;
                1) printf '%s' "$1" | encode ;;
                *) die 'usage: bfmaster encode [text]' ;;
            esac
            ;;
        decode)
            shift
            if [[ ${1:-} == -f ]]; then
                [[ $# == 2 ]] || { die 'usage: bfmaster decode -f file'; return 1; }
                [[ -f $2 && -r $2 ]] || { die "cannot read: $2"; return 1; }
                local source
                source=$(cat -- "$2") || return 1
                decode "$source"
            elif [[ $# == 1 ]]; then
                decode "$1"
            elif [[ $# == 0 ]]; then
                local source
                source=$(cat) || return 1
                decode "$source" </dev/null
            else
                die 'usage: bfmaster decode [program] | decode -f file'
            fi
            ;;
        repl)
            [[ $# -le 1 ]] || { die 'usage: bfmaster repl'; return 1; }
            repl
            ;;
        *) die "unknown command: $1 (try --help)" ;;
    esac
}

main "$@"
