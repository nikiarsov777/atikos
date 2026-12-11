# SPDX-License-Identifier: MIT
# atikOS port — bash completion.
# Completes package names only at the NAME position of:
#   port ignite on [HOURS] <NAME>
#   port ignite off <NAME>

_port() {
    local cur words cword
    if declare -F _init_completion >/dev/null 2>&1; then
        _init_completion || return
    else
        COMPREPLY=()
        cur="${COMP_WORDS[COMP_CWORD]}"
        words=("${COMP_WORDS[@]}")
        cword=$COMP_CWORD
    fi

    [ "${words[1]:-}" = ignite ] || return 0

    case "${words[2]:-}" in
        on)
            # on NAME            → cword=3
            # on HOURS NAME      → cword=4 and words[3] is a positive integer
            if [ "$cword" -eq 3 ] \
                || { [ "$cword" -eq 4 ] && [[ "${words[3]}" =~ ^[0-9]+$ ]]; }; then
                local aliases
                aliases=$(port _complete-ignite-on 2>/dev/null)
                COMPREPLY=($(compgen -W "$aliases" -- "$cur"))
            fi
            ;;
        off)
            if [ "$cword" -eq 3 ]; then
                local aliases
                aliases=$(port _complete-ignite-off 2>/dev/null)
                COMPREPLY=($(compgen -W "$aliases" -- "$cur"))
            fi
            ;;
    esac
}

complete -F _port port
