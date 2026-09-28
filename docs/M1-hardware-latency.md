# M1 — Hardware RT Latency (TBD)

Bare-metal cyclictest резултати за Reference Desktop и RT Reference
tracks.

**Status:** Populated post-M5 (когато имаме bootable ISO).

## Reference Desktop track

Hardware: **TBD** — избира се преди M5.

Планирани measurements:
- cyclictest baseline (idle)
- cyclictest под load (hackbench, stress-ng --cpu)
- Suspend/resume cycle jitter
- USB/audio hotplug jitter

Acceptance target (soft-RT):
- p99 < 200µs
- max < 1ms

## RT Reference Platform

Hardware: **TBD** — избира се post-alpha.

Acceptance target (hard-RT stretch):
- max < 100µs при heavy background load

---

*Този файл ще бъде обновен при първи successful bare-metal RT run.*
