#!/bin/sh
# SPDX-License-Identifier: MIT
set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO=$(CDPATH= cd -- "$HERE/../.." && pwd)

printf '[run] py_compile ports/port\n'
python3 -m py_compile "$REPO/ports/port"

printf '[run] sh -n on shell scripts\n'
for f in "$REPO/ports/build-package" "$REPO/ports/build-local" \
         "$REPO/ports/install-rootfs.sh" "$REPO/ports/watch-run" \
         "$REPO/ports/bootstrap-void-root.sh" \
         "$REPO/ports/tests/fakebin/sv" \
         "$REPO/ports/tests/run.sh" "$REPO/ports/tests/test_port.sh"; do
    sh -n "$f"
done
if command -v bash >/dev/null 2>&1; then
    bash -n "$REPO/ports/completions/port.bash"
fi
if command -v zsh >/dev/null 2>&1; then
    zsh -n "$REPO/ports/completions/_port"
fi

if command -v shellcheck >/dev/null 2>&1; then
    printf '[run] shellcheck\n'
    shellcheck "$REPO/ports/build-package" "$REPO/ports/build-local" \
        "$REPO/ports/install-rootfs.sh" "$REPO/ports/watch-run" \
        "$REPO/ports/bootstrap-void-root.sh" \
        "$REPO/ports/tests/run.sh" "$REPO/ports/tests/test_port.sh" || true
else
    printf '[run] shellcheck not installed; skipping\n'
fi

printf '[run] behavioural tests\n'
"$REPO/ports/tests/test_port.sh"
