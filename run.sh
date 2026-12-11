#!/bin/bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

cd "$REPO_ROOT"

log() {
    printf '[run] %s\n' "$*"
}

log "building atikOS Live ISO"
"$REPO_ROOT/build.sh"

log "booting Live ISO with the persistent virtual installer target"
"$REPO_ROOT/qemu.sh"

