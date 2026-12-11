# git-like-kernel — RETIRED

Тази бележка е superseded от нормативната спецификация:

**→ [`docs/GENERATIONS.md`](./docs/GENERATIONS.md)**

## Резюме на решенията

Оригиналната идея беше NixOS-подобен versioning "в ядрото". След
design pass:

- **Не** NixOS-style reproducibility (content-addressed store, declarative
  system). Това е v2 opt-in territory (Phase C), не v1.
- **Да** safety rollback: btrfs subvolume snapshots + per-generation
  manifest + Limine multi-entry menu + boot-count auto-recovery.
- **Не** kernel-level промени. Generation е OS-level primitive
  (installer + XBPS wrapper + bootloader integration), не kernel patch.

## Rollout

- Phase A (v0.1 / M6): btrfs layout + manifest, без rollback UI
- Phase B (v1.0 / M10): пълен `atikos-generation` CLI + rollback + watchdog
- Phase C (v2, TBD): transactional/declarative — само ако pilot feedback търси

Виж `docs/GENERATIONS.md` §§ 1–12 за пълния contract.
