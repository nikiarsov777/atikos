# M1 QEMU Development Baseline

Този документ описва методологията на **dev-qemu** cyclictest baseline
(`kernel/qemu/baseline.json`).

## Purpose

Регресионен детектор за:
- Kernel config корупция (загуба на PREEMPT_RT)
- Build pipeline breakage
- Fragment merge грешки

**Не е** hardware benchmark. QEMU virt jitter maskира реалната RT latency.

## Methodology

1. Build kernel с `qemu` профил (fastest, minimal deps).
2. Boot в KVM-accelerated QEMU (`-cpu host -enable-kvm`), 2 vCPU, 1G RAM.
3. Run: `cyclictest -q -l 20000 -p 80 -i 200 -m -D 10 -h 400`
   (20k loops, RT prio 80, 200µs interval, mlock, 10s duration).
4. Parse `Min/Avg/Max Latencies` от histogram summary.

## Signal interpretation

- **avg** е основният регресионен сигнал: стабилен между runs, при
  загуба на PREEMPT_RT avg скача 10–100x.
- **max** е шумен (QEMU host activity, scheduling). Информативен, но
  толерансът е широк (3x baseline).

## Tolerance

```
avg_limit = max(3, baseline_avg * 1.20)
max_limit = baseline_max * 3
```

Floor от 3µs предотвратява false positives при sub-µs jitter в
измерването.

## Recording a new baseline

```sh
./kernel/qemu-bench.sh --record
```

Кога да re-record:
- Kernel version bump.
- Intentional промяна в RT/timer конфигурация.
- Смяна на host CPU (baseline е host-dependent, но качеството на CI е
  regression-based, не абсолютно).

## Current baseline

Виж `kernel/qemu/baseline.json`. Записан на dev laptop (Debian trixie/sid,
kernel 6.18-host, KVM), маркиран `reference_hardware: false`.

## Не е:

- Hardware benchmark → използвай Reference Desktop track (M5+).
- Hard-RT certification → използвай RT Reference Platform (post-alpha).
- Cross-host comparable → baseline трябва да се re-record на всеки CI runner.
