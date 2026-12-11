# SPDX-License-Identifier: MIT
# Show the atikOS system summary in interactive terminal sessions.

case $- in
    *i*) ;;
    *) return ;;
esac

if command -v fastfetch >/dev/null 2>&1; then
    fastfetch
fi
