#!/bin/sh
# SPDX-License-Identifier: MIT
# atikOS port — behavioural tests. Runs as a regular user with isolated paths.
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PORT_BIN_SRC=$(CDPATH= cd -- "$HERE/.." && pwd)/port

: "${TMPDIR:=/tmp}"
work=$(mktemp -d "$TMPDIR/port-test.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
trap 'rm -rf -- "$work"; exit 1' HUP INT TERM

PORT_STORE="$work/port"
PORT_STATE_DIR="$work/var-lib-port"
PORT_LOCK_DIR="$work/run"
PORT_BIN="$work/bin"
PORT_SERVICES="$work/sv"
PORT_DEFAULT="$work/runsvdir"
PORT_ACTIVE="$work/service"
FAKEBIN="$HERE/fakebin"
SV_LOG="$work/sv.log"

export PORT_STORE PORT_STATE_DIR PORT_LOCK_DIR PORT_BIN PORT_SERVICES \
    PORT_DEFAULT PORT_ACTIVE SV_LOG
export PATH="$FAKEBIN:$PATH"
export SUDO_UID=$(id -u)

mkdir -p "$PORT_STORE" "$PORT_STATE_DIR" "$PORT_LOCK_DIR" \
    "$PORT_BIN" "$PORT_SERVICES" "$PORT_DEFAULT" "$PORT_ACTIVE"

# Seed one dummy package: joe-4.8 with binary `joe`.
mkdir -p "$PORT_STORE/joe-4.8/bin"
cat >"$PORT_STORE/joe-4.8/bin/joe" <<'STUB'
#!/bin/sh
exec sleep 300
STUB
chmod +x "$PORT_STORE/joe-4.8/bin/joe"

# Seed a second package: mc-4.8.33.
mkdir -p "$PORT_STORE/mc-4.8.33/bin"
cat >"$PORT_STORE/mc-4.8.33/bin/mc" <<'STUB'
#!/bin/sh
exec sleep 300
STUB
chmod +x "$PORT_STORE/mc-4.8.33/bin/mc"

cat >"$PORT_STATE_DIR/catalog.json" <<'JSON'
{
  "softwares": [
    {"name": "joe-4.8", "alias": "joe", "version": "4.8",
     "date_updated": "2026-12-10", "size": "1024 B",
     "terminal": true, "args": []},
    {"name": "mc-4.8.33", "alias": "mc", "version": "4.8.33",
     "date_updated": "2026-12-10", "size": "2048 B",
     "terminal": true, "args": []}
  ]
}
JSON

fail=0
pass=0
# Mimic sudo-run as the current uid; override ignite()'s root check by
# running as a fake root through a wrapper that unsets EUID isn't possible
# in sh, so we exercise the read-only paths directly and the write path
# through a Python re-entry that monkey-patches geteuid.
run() {
    name="$1"; shift
    printf '[test] %s ... ' "$name"
    if "$@" >"$work/last.out" 2>"$work/last.err"; then
        printf 'ok\n'
        pass=$((pass + 1))
    else
        printf 'FAIL\n--- stdout\n'
        cat "$work/last.out"
        printf -- '--- stderr\n'
        cat "$work/last.err"
        fail=$((fail + 1))
    fi
}

run_grep() {
    name="$1"; pattern="$2"; shift 2
    printf '[test] %s ... ' "$name"
    if "$@" >"$work/last.out" 2>"$work/last.err" \
        && grep -q "$pattern" "$work/last.out"; then
        printf 'ok\n'
        pass=$((pass + 1))
    else
        printf 'FAIL (pattern=%s)\n--- stdout\n' "$pattern"
        cat "$work/last.out"
        printf -- '--- stderr\n'
        cat "$work/last.err"
        fail=$((fail + 1))
    fi
}

run_fail() {
    name="$1"; pattern="$2"; shift 2
    printf '[test] %s ... ' "$name"
    if "$@" >"$work/last.out" 2>"$work/last.err"; then
        printf 'FAIL (expected non-zero exit)\n'
        fail=$((fail + 1))
    elif grep -q "$pattern" "$work/last.err"; then
        printf 'ok\n'
        pass=$((pass + 1))
    else
        printf 'FAIL (stderr missing: %s)\n--- stderr\n' "$pattern"
        cat "$work/last.err"
        fail=$((fail + 1))
    fi
}

# --- read-only tests ---
run_grep t01-search-joe       'joe'  "$PORT_BIN_SRC" search joe
run       t02-search-empty            "$PORT_BIN_SRC" search nonexistent
run_grep t03-list-contains-joe 'joe'  "$PORT_BIN_SRC" list
run_grep t04-list-contains-mc  'mc'   "$PORT_BIN_SRC" list
run_grep t05-info-joe          'alias:[[:space:]]*joe' "$PORT_BIN_SRC" info joe
run_fail t06-info-missing      'No such package' "$PORT_BIN_SRC" info nonexistent
run_fail t07-invalid-id        'Invalid package identifier' "$PORT_BIN_SRC" info '../etc'
run_grep t08-complete-on       'joe' "$PORT_BIN_SRC" _complete-ignite-on
run       t09-status-empty             "$PORT_BIN_SRC" status

# --- write-path tests via Python re-entry that fakes geteuid ---
# Python wrapper that monkey-patches os.geteuid → 0 so we can exercise ignite()
# without actually being root.
cat >"$work/run-as-root.py" <<PY
import os, runpy, sys
os.geteuid = lambda: 0
sys.argv = ["port"] + sys.argv[1:]
runpy.run_path("$PORT_BIN_SRC", run_name="__main__")
PY

run       t10-ignite-on-joe         python3 "$work/run-as-root.py" ignite on joe
run_grep t11-state-has-joe   '"alias": "joe"' cat "$PORT_STATE_DIR/ignited.json"
run       t12-link-exists            test -L "$PORT_BIN/joe"
run       t13-service-exists         test -f "$PORT_SERVICES/service.joe/run"
run       t14-enabled-symlink        test -L "$PORT_DEFAULT/service.joe"

# status should now show joe
run_grep t15-status-shows-joe 'joe' "$PORT_BIN_SRC" status

# Idempotent re-ignite with new deadline: should update ignit-off, not error.
run       t16-reignite-timed        python3 "$work/run-as-root.py" ignite on 2 joe
run_grep t17-deadline-set   '"ignit-off": [0-9]' cat "$PORT_STATE_DIR/ignited.json"

# Different version of same alias must be rejected.
mkdir -p "$PORT_STORE/joe-5.0/bin"
cp "$PORT_STORE/joe-4.8/bin/joe" "$PORT_STORE/joe-5.0/bin/joe"
python3 - <<'PY' "$PORT_STATE_DIR/catalog.json"
import json, sys
p = sys.argv[1]
data = json.loads(open(p).read())
data["softwares"].append({"name":"joe-5.0","alias":"joe","version":"5.0",
    "date_updated":"2026-12-10","size":"1024 B","terminal":True,"args":[]})
open(p,"w").write(json.dumps(data))
PY
run_fail t18-version-conflict 'Extinguish the existing version first' \
    python3 "$work/run-as-root.py" ignite on joe-5.0
# Remove the dupe catalog entry for cleanliness.
python3 - <<'PY' "$PORT_STATE_DIR/catalog.json"
import json, sys
p = sys.argv[1]
data = json.loads(open(p).read())
data["softwares"] = [s for s in data["softwares"] if s["name"] != "joe-5.0"]
open(p,"w").write(json.dumps(data))
PY

run_grep t19-complete-off-has-joe 'joe' "$PORT_BIN_SRC" _complete-ignite-off

# Simulate runit creating the supervised symlink so extinguish invokes `sv`.
ln -s "$PORT_SERVICES/service.joe" "$PORT_ACTIVE/service.joe"

# Extinguish and check cleanup.
run       t20-ignite-off           python3 "$work/run-as-root.py" ignite off joe
run       t21-link-gone            sh -c "! test -L $PORT_BIN/joe"
run       t22-service-gone         sh -c "! test -d $PORT_SERVICES/service.joe"
run_grep t23-sv-stop-invoked 'force-stop' cat "$SV_LOG"

# Expired record cleanup via _boot.
python3 - <<'PY' "$PORT_STATE_DIR/ignited.json" "$PORT_STORE"
import json, sys, time, os
p, store = sys.argv[1], sys.argv[2]
# Create expired record manually.
expired = {"name":"mc-4.8.33","alias":"mc","version":"4.8.33",
           "date_updated":"2026-12-10","size":"2048 B","terminal":True,
           "args":[],"uid":os.getuid(),"session":{},"ignit-off":1}
# Also create a fake symlink + service so extinguish sees something to clean.
open(p,"w").write(json.dumps({"ignited":[expired]}))
PY
run       t24-boot-sweeps-expired  python3 "$work/run-as-root.py" _boot
run_grep t25-ignited-empty '"ignited": \[\]' cat "$PORT_STATE_DIR/ignited.json"

# Manual packages expose a command without starting a runit service.
mkdir -p "$PORT_STORE/qemu-10.2.3/bin"
cp "$PORT_STORE/joe-4.8/bin/joe" "$PORT_STORE/qemu-10.2.3/bin/qemu-system-x86_64"
ln -s qemu-system-x86_64 "$PORT_STORE/qemu-10.2.3/bin/qemu"
python3 - "$PORT_STATE_DIR/catalog.json" <<'PY'
import json
from pathlib import Path
import sys

catalog = Path(sys.argv[1])
data = json.loads(catalog.read_text())
data["softwares"].append({"name": "qemu-10.2.3", "alias": "qemu", "manual": True})
catalog.write_text(json.dumps(data))
PY
run t26-ignite-manual python3 "$work/run-as-root.py" ignite on 1 qemu
run t27-manual-link test -x "$PORT_BIN/qemu"
run t28-manual-service-absent test ! -e "$PORT_SERVICES/service.qemu"
run t29-manual-service-disabled test ! -L "$PORT_DEFAULT/service.qemu"
run t30-extinguish-manual python3 "$work/run-as-root.py" ignite off qemu
run t31-manual-link-removed test ! -L "$PORT_BIN/qemu"

printf '\n[test] %d passed, %d failed\n' "$pass" "$fail"
exit "$fail"
