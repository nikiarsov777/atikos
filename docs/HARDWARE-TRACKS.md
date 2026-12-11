# atikOS Hardware Tracks

atikOS validation се разделя на **три отделни tracks**, всеки със собствена
цел и критерий за приемливост.

```
Reference hardware
├── Reference Desktop     ← atikOS desktop compatibility
├── RT Reference          ← cyclictest / PREEMPT_RT validation
└── QEMU                  ← deterministic CI regression
```

## 1. QEMU (deterministic CI)

- **Роля:** Регресионен детектор за kernel config, build pipeline и rootfs.
- **Използва се за:** Всяка commit CI, локални dev итерации.
- **Профил:** `qemu` (минимален, virtio-only).
- **Ключов сигнал:** cyclictest `avg` (стабилен).
- **Не е:** representative за реален hardware latency.

Файлове:
- `kernel/qemu-bench.sh`
- `kernel/qemu/baseline.json` (dev baseline, `reference_hardware: false`)
- `kernel/qemu/cyclictest-reference.txt` (последен run)

## 2. Reference Desktop (TBD)

- **Роля:** Compatibility valid target — fixed hardware, представителен за
  типичен atikOS desktop потребител (sysadmin / dev).
- **Използва се за:** Bare-metal ISO boot, desktop UX regression, driver
  coverage (WiFi, GPU, audio, USB, sleep).
- **Профил:** `generic`.
- **Ключов сигнал:** Bare-metal cyclictest `p99 < 200µs, max < 1ms` (soft-RT).
- **Hardware:** Отделна target машина (**TBD** — избира се преди M5).

## 3. RT Reference Platform (TBD)

- **Роля:** Hard-RT validation — минимален jitter под тежко натоварване.
- **Използва се за:** Alpha+ release validation.
- **Профил:** Отделен `rt-reference` (TBD; вероятно `generic` + isolated cores).
- **Ключов сигнал:** cyclictest `max < 100µs` при hackbench/stress-ng load.
- **Hardware:** TBD (кандидати: Intel NUC с TSN, ThinkPad с известни RT
  характеристики, embedded x86 board).

---

## Baseline distinction (важно)

Не смесваме "dev baseline" с "reference baseline":

| Slot | reference_hardware | Purpose | Пример файл |
|---|---|---|---|
| dev-qemu | false | CI regression detection | `kernel/qemu/baseline.json` |
| ref-desktop | true | Physical HW compat validation | TBD (пост-M5) |
| ref-rt | true | Hard-RT certification | TBD (пост-alpha) |
