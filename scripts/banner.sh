luxid_terminal() {
    [ -t 1 ] && [ "${TERM:-dumb}" != dumb ]
}

luxid_style() {
    if luxid_terminal && [ -z "${NO_COLOR:-}" ]; then
        printf '\033[%sm%s\033[0m' "$1" "$2"
    else
        printf '%s' "$2"
    fi
}

luxid_heading() {
    luxid_style '1' "$1"
    printf '\n'
}

luxid_error() {
    if luxid_terminal; then
        luxid_style '1;31' Error
        printf '\n  %s\n' "$1"
        if [ "$#" -gt 1 ]; then
            printf '\n'
            luxid_heading 'Next step'
            printf '  %s\n' "$2"
        fi
    else
        printf '%s\n' "$@"
    fi
} >&2

luxid_row() {
    printf '  '
    luxid_style '36' "$2"
    if [ "$(($1 + ${#3} + 4))" -le "$luxid_columns" ] && [ "${#2}" -le "$1" ]; then
        printf '%*s  %s\n' "$(($1 - ${#2}))" '' "$3"
    else
        printf '\n    %s\n' "$3"
    fi
}

luxid_banner() {
    release=$1
    IFS= read -r version < "$release/src/engine/VERSION"

    if luxid_terminal; then
        printf '\n'
        dimensions=$(stty size <&3 2>/dev/null) || dimensions=
        luxid_columns=${dimensions##* }
        case "$luxid_columns" in ''|0|*[!0-9]*) luxid_columns=80 ;; esac
        if [ "$luxid_columns" -ge 44 ]; then
            if [ -z "${NO_COLOR:-}" ]; then printf '\033[1;33m'; fi
            case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
                *UTF-8*|*utf-8*|*UTF8*|*utf8*)
                    if [ "$luxid_columns" -ge 80 ]; then
                        cat "$release/resources/brand/banner.txt"
                    else
                        cat "$release/resources/brand/wordmark.txt"
                    fi
                    ;;
                *)
                    cat <<'ART'
L      U   U  X   X  III  DDDD
L      U   U   X X    I   D   D
L      U   U    X     I   D   D
L      U   U   X X    I   D   D
LLLLL   UUU   X   X  III  DDDD
ART
                    ;;
            esac
            if [ -z "${NO_COLOR:-}" ]; then printf '\033[0m'; fi
            printf '\n'
        fi
        luxid_style '1' "Luxid $version"
        printf '\n\n'
    else
        printf 'Luxid %s\n\n' "$version"
    fi
} 3<&1
