#!/usr/bin/env bash
# bfmaster - brainfuck interpreter and byte encoder
# SPDX-License-Identifier: WTFPL
#
# Bash 3.2+.  Keep stdin for data, stdout for results, stderr for diagnostics.

export LC_ALL=C

VERSION=1.1.0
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
    decode -c           execute code from the clipboard
    copy                copy stdin to the system clipboard
    fortune             print an unhelpful fortune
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

# Clipboard access is explicit.  Prefer the platform's native provider.
clipboard_write()
{
    if command -v pbcopy >/dev/null 2>&1; then
        pbcopy
    elif [[ -n ${WAYLAND_DISPLAY:-} ]] && command -v wl-copy >/dev/null 2>&1; then
        wl-copy
    elif [[ -n ${DISPLAY:-} ]] && command -v xclip >/dev/null 2>&1; then
        xclip -selection clipboard
    elif [[ -n ${DISPLAY:-} ]] && command -v xsel >/dev/null 2>&1; then
        xsel --clipboard --input
    else
        die 'clipboard unavailable (need pbcopy, wl-copy, xclip, or xsel)'
    fi
}

clipboard_read()
{
    if command -v pbpaste >/dev/null 2>&1; then
        pbpaste
    elif [[ -n ${WAYLAND_DISPLAY:-} ]] && command -v wl-paste >/dev/null 2>&1; then
        wl-paste --no-newline
    elif [[ -n ${DISPLAY:-} ]] && command -v xclip >/dev/null 2>&1; then
        xclip -selection clipboard -o
    elif [[ -n ${DISPLAY:-} ]] && command -v xsel >/dev/null 2>&1; then
        xsel --clipboard --output
    else
        die 'clipboard unavailable (need pbpaste, wl-paste, xclip, or xsel)'
    fi
}

# An original, deliberately unhelpful fortune database.  No network required.
fortune()
{
    local -a cookies=(
        'Good news: your expectations were already low.'
        'Your patience is admirable. Your decisions remain under review.'
        'Today is a good day to avoid making things worse.'
        'The universe has received your request. It declined to respond.'
        'A closed door is sometimes just a correct decision.'
        'Your future looks bright. Lower the monitor brightness.'
        'Luck favors the prepared. This cookie cannot help you.'
        'Your next mistake will be remarkably well documented.'
        'Somewhere, a rubber duck is disappointed in you.'
        'Confidence is not a substitute for a working backup.'
        'A wise person learns from mistakes. You are providing plenty of material.'
        'You cannot control everything. Start by controlling that reaction.'
        'The road to success is paved with tasks you keep postponing.'
        'The stars have aligned. Your calendar has not.'
        'You asked for a sign. Here is a disappointing one.'
        'Your plans are ambitious. Reality has requested a meeting.'
        'A little humility would be a refreshing plot twist.'
        'Today, try becoming the person your README claims you are.'
        'Great things take time. Apparently, so do your small things.'
        'A new opportunity approaches. Try not to overthink it into extinction.'
        'You are closer to your breakthrough than to a clean working tree.'
        'The answer was simple. You made it a project.'
        'Nothing is permanent, except that embarrassing commit message.'
        'Rest assured: the problem will survive your optimism.'
        'Your instinct is excellent at detecting problems it created.'
        'The best time to act was yesterday. Here we are.'
        'Take the scenic route. Your shortcuts have a poor record.'
        'The cookie broke. Consider it a performance review.'
        'An unexpected visitor approaches. It is another deadline.'
        'You deserve a second chance. Try not to invoice it.'
        'Your greatest talent may be turning a minor issue into a ticket.'
        'Today you will learn something. Ideally before deploying it.'
        'A calm mind solves problems. A dramatic one opens an incident bridge.'
        'Your destiny awaits. It is not particularly impressed.'
        'You may be right. This would be an interesting change of pace.'
        'You are not behind schedule. The schedule has simply moved on.'
        'Before seeking enlightenment, try reading the error message.'
        'The next chapter is yours. Please proofread it.'
        'You are one good decision away from requiring two fewer apologies.'
        'The answers lie within. Unlike your documentation, they exist somewhere.'
        'Someone believes in you. They have not seen your branch history.'
        'The silence you hear is not wisdom. It is a lack of notifications.'
        'You can have a fresh start. The old logs will remain.'
        'A miracle is possible. Reproducibility would be preferable.'
        'Your comfort zone is starting to look like a production environment.'
        'Remember: even the best-laid plans can return exit status 1.'
        'You have unlimited potential and a remarkably finite attention span.'
        'The world owes you nothing. This cookie is introductory evidence.'
        'Some battles are worth fighting. That argument about tabs was not one.'
        'Have a wonderful day, or at least an adequately functional one.'
    )

    printf '%s\n' "${cookies[RANDOM % ${#cookies[@]}]}"
}

banner()
{
    cat >&2 <<'BANNER'
######    ########  ##      ##    ####      ######  ########  ########  ######
##....##  ##....... ####  ####. ## ...##  ## ......  .####... ##....... ##....##
##.   ##. ##.       ##..## .##. ##.   ##. ##.         ####.   ##.       ##.   ##
###### .. ######    ##.  .. ##. ########.  .####      ####.   ######    ###### .
##....##  ##.....   ##.     ##. ##....##.    ...##    ####.   ##.....   ##..##.
##.   ##. ##.       ##.     ##. ##.   ##.       ##.   ####.   ##.       ##.  .##
###### .. ##.       ##.     ##. ##.   ##. ###### ..   ####.   ########  ##.   ##
 ......    ..        ..      ..  ..    ..  ......      ....    ........  ..    .
BANNER
    printf '\nbfmaster %s | brainfuck interpreter / encoder\ntype help for commands.\n' "$VERSION" >&2
}

repl_help()
{
    printf '%s\n' \
        'encode [text]       text -> brainfuck' \
        'decode [program]    brainfuck -> output' \
        'decode -c           execute code from clipboard' \
        'decode -l           execute last encoded program' \
        'copy                copy last encoded program' \
        'fortune             open an unhelpful fortune cookie' \
        'help                list commands' \
        'quit                Leave me ? ):' >&2
}

# Keep the last encoding in session memory; modify clipboard only on request.
repl()
{
    local line cmd arg data encoded last='' have_last=0
    banner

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
                encoded=$(printf '%s' "$arg" | encode) || continue
                last=$encoded
                have_last=1
                printf '%s\n' "$last"
                ;;
            copy)
                if (( ! have_last )); then
                    die 'nothing to copy (encode something first)'
                    continue
                fi
                if printf '%s' "$last" | clipboard_write; then
                    printf 'copied %d bytes to clipboard.\n' "${#last}" >&2
                fi
                ;;
            decode)
                if [[ $line == decode ]]; then
                    printf 'code> ' >&2
                    IFS= read -r arg || break
                fi
                case $arg in
                    -c|--clipboard) arg=$(clipboard_read) || continue ;;
                    -l|--last)
                        if (( ! have_last )); then
                            die 'nothing to decode (encode something first)'
                            continue
                        fi
                        arg=$last
                        ;;
                esac
                data=
                if [[ $arg == *,* ]]; then
                    printf 'input> ' >&2
                    IFS= read -r data || break
                fi
                printf '%s' "$data" | decode "$arg"
                printf '\n'
                ;;
            fortune) fortune ;;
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
            elif [[ ${1:-} == -c || ${1:-} == --clipboard ]]; then
                [[ $# == 1 ]] || { die 'usage: bfmaster decode -c'; return 1; }
                local source
                source=$(clipboard_read) || return 1
                decode "$source"
            elif [[ $# == 1 ]]; then
                decode "$1"
            elif [[ $# == 0 ]]; then
                local source
                source=$(cat) || return 1
                decode "$source" </dev/null
            else
                die 'usage: bfmaster decode [program] | decode -f file | decode -c'
            fi
            ;;
        copy)
            [[ $# == 1 ]] || { die 'usage: bfmaster copy < input'; return 1; }
            clipboard_write
            ;;
        fortune)
            [[ $# == 1 ]] || { die 'usage: bfmaster fortune'; return 1; }
            fortune
            ;;
        repl)
            [[ $# -le 1 ]] || { die 'usage: bfmaster repl'; return 1; }
            repl
            ;;
        *) die "unknown command: $1 (try --help)" ;;
    esac
}

main "$@"
