# BGOS Generation System

*Normative specification. Source of truth for Phase A implementation and
Phase B contract.*

*Status: design-locked 2026-09-30. Implementation phased (see §9).*

---

## 1. Goal

Provide **safety rollback** of the BGOS system state after a bad update
(kernel regression, broken package, misconfigured `/etc`).

**Non-goals (v1):**
- Full declarative/reproducible system model (NixOS-style). Reserved for
  possible v2 (see §10).
- Cryptographic manifest signing (v2).
- Multi-user profile isolation.

---

## 2. Model

A **generation** is a named, immutable snapshot of the BGOS system state
at the moment a state-changing transaction completes.

### 2.1 Schema

Persisted as `/bgos/generations/<id>/manifest.json`:

```
Generation
├── id              monotonic uint (1, 2, 3, ...)
├── parent          id | null                (null only for gen 1)
├── created_at      ISO-8601 UTC
├── kernel          { version, package, bzImage, initramfs }
├── rootfs_subvol   btrfs subvolume name (e.g. "@gen-42")
├── packages        { <pkgname>: "<version>_<revision>" }   from xbps-query -l
├── config_rev      sha256 of tar-c-sorted /etc contents
├── trigger         install | pkg-txn | kernel-update | manual
├── reason          free-form string (optional)
└── status          pending | good | bad
```

### 2.2 Status lifecycle

```
       create
         │
         ▼
      pending  ─── boot fails N times ──▶  bad
         │
     confirm (auto after successful boot + watchdog OK,
              or manual `bgos-generation confirm`)
         │
         ▼
       good  ─── `bgos-generation mark-bad` ──▶  bad
```

Only `good` generations are rollback targets in the default bootloader
menu. `pending` and `bad` are reachable through an "Advanced" submenu.

### 2.3 Rollback contract (normative)

**Rolls back with a generation:**

- `/` (subvolume `@`)
- `/etc`
- `/usr`
- Kernel image + initramfs (references from manifest)
- Installed package set

**Preserved across rollback (never reverted):**

- `/home` (subvolume `@home`)
- `/var/log` (subvolume `@var-log`)
- `/var/cache` (subvolume `@var-cache`)
- `/bgos/generations/*` (metadata is self-preserving)
- User documents, browser profiles, SSH keys, personal data (all under
  `/home` or explicit user dirs)

Rollback is **time travel of system state**, not of user state.

---

## 3. On-disk layout

### 3.1 Btrfs subvolume layout (installer-enforced)

```
<btrfs top-level>
├── @              → mounted as /              (active rootfs)
├── @home          → mounted as /home          (never rolled back)
├── @var-log       → mounted as /var/log       (never rolled back)
├── @var-cache     → mounted as /var/cache     (never rolled back)
├── @bgos          → mounted as /bgos          (metadata + kernel store)
└── @gen-<id>      snapshot of @ per generation (read-only)
```

Rationale for excluding `/var/log` and `/var/cache`: logs are forensic
evidence of *why* we rolled back and must survive; caches are ephemeral
regenerable data with no rollback value.

### 3.2 `/bgos/` layout

```
/bgos/
├── current                → symlink to generations/<id>/    (active gen)
├── generations/
│   └── <id>/
│       ├── manifest.json
│       └── etc.sha256               (config_rev material)
├── kernels/
│   └── <kver>/
│       ├── bzImage
│       ├── initramfs
│       └── modules/                 (or symlink into /usr/lib/modules)
└── store/                           (reserved, empty in v1; potential v2 use)
```

**Rule:** the current generation is identified by the `/bgos/current`
symlink on the active subvolume. The kernel cmdline `bgos.gen=<N>` is
**input-only** (a boot-time selector) and never a state store.

---

## 4. Kernel cmdline namespace: `bgos.*`

Reserved for BGOS. Semantics:

| Key | Type | Meaning |
|---|---|---|
| `bgos.gen=<N>` | input | Boot generation `<N>` instead of `current`. Set by bootloader entry for rollback targets. |
| `bgos.rollback=1` | input | Hint to userspace: this boot is a rollback. Do NOT auto-confirm the target as good, do NOT create a new generation on package/config actions until user explicitly confirms. |

Absence of `bgos.gen=` → boot whatever `/bgos/current` points to.

Future `bgos.*` keys reserved; no other subsystem may use this
namespace.

---

## 5. Kernel packaging model

- Kernels are **per-version co-installable** XBPS packages:
  `linux-bgos-6.12.111`, `linux-bgos-6.12.112`, ...
- A meta-package `linux-bgos` depends on the currently blessed version.
- Kernel package install hook copies `bzImage` + builds `initramfs` into
  `/bgos/kernels/<kver>/` and registers the version.
- Removing a kernel package is **not** automatic; `bgos-generation gc`
  removes kernel versions no longer referenced by any retained
  generation.

XBPS must be configured so kernel upgrades do NOT purge modules of the
previous version while any generation still references it.

---

## 6. Bootloader integration (Limine, M5+)

Generated `limine.conf` structure:

```
:BGOS (gen <current>)
    PROTOCOL=linux
    KERNEL_PATH=boot():/bgos/kernels/<kver>/bzImage
    MODULE_PATH=boot():/bgos/kernels/<kver>/initramfs
    CMDLINE=root=UUID=<uuid> rootflags=subvol=@ rw <rt-params>

:Previous generations
    :gen-<N> (<date>, good)
        CMDLINE=... rootflags=subvol=@gen-<N> bgos.gen=<N> bgos.rollback=1
    ...

:Advanced
    :pending / bad generations, rescue shell, memtest, etc.
```

**Regeneration:** any `bgos-generation` state change or kernel package
transaction triggers `bgos-limine-regen` (Phase B).

**Boot-count auto-recovery (Phase B):** Limine's boot-counting feature
tracks failed boots per entry; after configurable threshold (default 3)
the entry is skipped and previous `good` becomes default.

---

## 7. CLI surface: `bgos-generation`

Phase B deliverable. POSIX sh where possible; `jq` allowed for JSON.

```
bgos-generation list                     Tabular: id, date, kernel, status, current
bgos-generation show <id>                Pretty-print manifest.json
bgos-generation diff <a> <b>             Packages + config diff
bgos-generation rollback <id>            Set <id> as next-boot default
bgos-generation confirm                  Mark current pending → good
bgos-generation mark-bad <id>            Force status = bad
bgos-generation gc [--keep N]            Prune per retention policy
bgos-generation create --reason <str>    Manual snapshot
```

Exit codes: 0 success, 1 user error, 2 system error, 3 not found.

---

## 8. Trigger points

| Trigger | Producer | When |
|---|---|---|
| `install` | `bgos-install` | Final step of installer (gen 1) |
| `pkg-txn` | `bgos-upgrade` wrapper (XBPS + hooks) | Pre-transaction |
| `kernel-update` | `linux-bgos-<ver>` XBPS install hook | Pre-install |
| `manual` | user | `bgos-generation create` |

`bgos-upgrade` is a thin wrapper around `xbps-install` that:
1. Creates pre-transaction generation snapshot
2. Runs the XBPS transaction
3. Regenerates Limine entries
4. Leaves the new state as `current` (pending until confirmed)

Direct `xbps-install` invocation is allowed but bypasses generation
tracking (documented caveat).

---

## 9. Phased implementation

### Phase A — v0.1 (target: M6 installer window)

**Scope:** Establish layout and metadata. NO rollback UI, NO XBPS hooks,
NO watchdog.

Deliverables:
- Installer offers btrfs default with the §3.1 layout
- `/bgos/` tree created; `generations/1/manifest.json` written at install
- `install-kernel.sh` installs into `/bgos/kernels/<kver>/`
- Limine boot config points at `subvol=@` with a single entry
- `docs/GENERATIONS.md` (this document) is authoritative

**Acceptance:** fresh install produces valid `manifest.json` matching
this spec; `/bgos/current` symlink resolves; system boots.

### Phase B — v1.0 (new milestone M10, post-alpha)

**Scope:** Full production rollback.

Deliverables:
- `bgos-generation` CLI (§7)
- `bgos-upgrade` XBPS wrapper with pre-txn snapshot
- Limine multi-entry menu (auto-regenerated)
- `bgos-gen-confirm` runit service (watchdog → auto-confirm pending)
- Failed-boot counter → auto-rollback (§6)
- Default retention: keep last 10 `good` + all `pending` under 7 days
- Kernel package co-install model working end-to-end

**Acceptance:** install → upgrade → deliberately break userspace →
rollback from bootloader restores boot; upgrade → kernel regression →
auto-rollback after 3 failed boots.

### Phase C — v2 (opt-in, TBD)

Deferred until Phase B has field feedback. Candidates:
- Manifest signing with BGOS repo key
- OSTree adoption for `/usr` atomicity
- Declarative `bgos-declare` reconciler
- Content-addressed `/bgos/store/`

No design commitment now.

---

## 10. Relation to NixOS / Guix / OSTree

BGOS deliberately **does not** adopt content-addressed stores in v1.
Rationale:

- XBPS + Void package flow is a fixed architectural decision (CLAUDE.md)
- Safety rollback covers ~95% of the practical user need
- Full reproducibility is a separate product surface, not a bolt-on

Users who need declarative reproducibility should use NixOS/Guix. BGOS
targets: real-time Linux with a safety net.

---

## 11. Open items (non-blocking for Phase A)

Tracked for Phase B design:

- Failed-boot threshold: default 3, configurable via `/etc/bgos/rollback.conf`?
- gc retention: fixed 10, or age-based, or user-pinnable?
- Interaction with `bgos-rt-tune`: does runtime tuning create a
  generation? (Current lean: **no** — runtime tuning is ephemeral state)
- Kernel modules per-generation: shared under `/usr/lib/modules/<kver>`
  works given per-version co-installable packages; must verify XBPS
  does not garbage-collect module trees still referenced by a retained
  generation.
- LUKS interaction: subvolume layout is transparent to dm-crypt;
  installer must integration-test the encrypted path.

---

## 12. Terminology

- **Generation** — the immutable snapshot record described in §2.
- **Active** — the generation whose subvol is currently mounted at `/`
  (i.e. what `/bgos/current` points to on that subvol).
- **Blessed kernel** — the kernel version referenced by the current
  generation's manifest.
- **Retained** — generation not eligible for gc.
- **Rollback boot** — boot with `bgos.rollback=1` cmdline.
