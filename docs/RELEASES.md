# atikOS Releases

Two-track versioning:

## Internal milestone tags

Git tags, marking incremental engineering milestones.

Format: `v0.<Y>.<Z>-m<N>`
- `<Y>.<Z>` — minor progression
- `-m<N>` — milestone from CLAUDE.md

Not user-facing.

## Public release channels

Independent from git tag scheme.

| Channel | Meaning |
|---|---|
| `alpha-N` | Early testing, ISO boots, installer runs, no stability guarantees |
| `beta-N`  | Feature-complete, wider testing, RT budgets met on Reference Desktop |
| `rc-N`    | Release candidate |
| `1.0.0`   | First stable |

## Mapping table

| Public release | Git tag | Date | Notes |
|---|---|---|---|
| (pre-alpha) | `v0.0.1-m1` | 2026-09-28 | RT kernel builds + boots in QEMU |
| (pre-alpha) | `v0.0.2-m2` | 2026-09-28 | Minimal Void-based rootfs (328 MB), runit boots to shell in QEMU |
| ... | ... | ... | ... |
| `alpha-1` | TBD | TBD | М9 = bootable ISO + installer + RT tune + Generation Phase A |
| `beta-1`  | TBD | TBD | Ships Generation Phase B (rollback от Limine, watchdog) |
| `1.0.0`   | TBD | TBD | RT budgets met on Reference Desktop; Phase B stable |

## Feature gates

| Public release | Required |
|---|---|
| `alpha-N` | ISO boots on Reference Desktop, installer runs, Generation Phase A (btrfs layout + `manifest.json`), RT kernel with `PREEMPT_RT=y` |
| `beta-N`  | Generation Phase B (atikos-generation CLI, Limine multi-entry rollback, boot-count auto-recovery, `atikos-upgrade` XBPS wrapper), soft-RT budgets on Reference Desktop |
| `1.0.0`   | Phase B stable за 2+ месеца от beta, hard-RT stretch измерен на RT Reference |
