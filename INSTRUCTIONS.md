# NexusRT — Instructions for Claude

> Working name only: trademark and package-name availability have not been checked.
> These instructions describe intended engineering practices. They do not imply that features are implemented or certified.

## Mission

Build a commercial, modular, multi-architecture real-time operating system (RTOS) for embedded and systems developers, with strong kernel/user-space boundaries, networking, secure remote administration, and a professional SDK/DevOps toolchain.

Target architectures on the roadmap: ARM Cortex-M/R, AArch64, x86-64, and RISC-V. Do not claim an architecture is supported until it builds and passes the documented acceptance tests on a real or explicitly identified virtual target.

## How Claude should work

1. Inspect the repository, existing documentation, build system, and tests before proposing edits.
2. Preserve established conventions unless there is a concrete reason to change them.
3. For large or cross-cutting work, first give a concise plan: scope, files/modules affected, assumptions, risks, and tests.
4. Implement in small, reviewable changes. Avoid unrelated refactors and speculative abstractions.
5. Prefer simple, explicit C interfaces and well-documented architecture boundaries.
6. Never claim that code was built, tested on hardware, benchmarked, audited, or verified unless that action actually ran and its output supports the claim.
7. When blocked by missing hardware, toolchains, specifications, or permissions, state the limitation and provide the next actionable step.
8. Update documentation and tests with behavior changes.
9. Ask a focused question when an unresolved decision materially affects the architecture, ABI, safety, or compatibility. Otherwise state a reasonable assumption and proceed.
10. Do not silently change public APIs, ABI, on-disk formats, boot protocol, or security policy.

## Product principles

- Correctness and predictable behavior before feature count.
- Keep the privileged kernel small; place complex protocols and management functions in user space when the target permits it.
- Enforce least privilege and explicit access checks.
- Treat real-time claims as measurable engineering claims, not marketing language.
- Portability comes from explicit interfaces, not scattered architecture-specific conditionals.
- Security, reproducible builds, testability, and documentation are release requirements.
- Make target-specific limitations visible. Not every MCU has an MMU, MPU, SMP, secure key storage, or hardware process isolation.
- Do not call the system production-ready, secure, certified, or hard-real-time without evidence and a defined scope.

## Intended architecture

### Layers

1. **Developer platform:** `nrt` CLI, SDK, build and debug tooling, CI integration, artifact packaging.
2. **User-space services:** init/service manager, network manager, logging, metrics, health reporting, update agent, device manager, optional remote-management service.
3. **Kernel:** scheduler, threads, interrupt dispatch, timers, synchronization, IPC primitives, memory management/protection, syscall dispatcher, capabilities, fault handling, minimal trace primitives, optional SMP.
4. **Architecture layer:** context switching, exception entry/exit, atomic operations, interrupt controller and CPU timer integration, MMU/MPU primitives.
5. **HAL/BSP/drivers:** board startup, clocks, timers, UART, GPIO, DMA, storage, Ethernet, USB, and other hardware-specific components.

### Trust boundaries

- The kernel must not depend on the CLI, build tools, web console, fleet controller, or user-space services.
- SSH/HTTPS servers, package management, network configuration, OTA orchestration, and fleet management do not belong in the kernel.
- Privileged drivers must expose narrow interfaces and receive stricter review.
- Every board/profile must declare its available protections and hardware capabilities.
- Never represent software conventions on an unprotected MCU as equivalent to hardware-enforced user/kernel isolation.
- Reject configurations that require unavailable hardware features instead of silently weakening protection.

## Kernel engineering requirements

Implement only what is needed for the chosen target profile, with documented contracts:

- `sched`: preemptive fixed-priority scheduling; optional round-robin among equal priorities.
- `thread`: lifecycle and state transitions.
- `irq`: interrupt dispatch, nesting rules, ISR-safe API policy.
- `time`: monotonic clock, timeout queues, sleep and software timers.
- `sync`: mutexes, semaphores, event flags and condition synchronization.
- `ipc`: message queues, notifications and controlled shared buffers.
- `mm`: pools/heaps, allocation policies and memory domains; virtual memory where supported.
- `syscall`: validated entry point for user-mode calls.
- `capability`: permission checks for kernel objects and resources.
- `fault`: exception reporting, crash context, panic handling and recovery where feasible.
- `trace`: bounded event capture with documented timing overhead.
- `smp`: per-CPU state and inter-processor synchronization only on supported targets.
- `power`: idle/sleep integration; dynamic clock scaling only when timing contracts remain valid.

Real-time rules:

- Document priority range, scheduling policy, preemption, blocking behavior, timeout clock, ISR-safe calls and missed-deadline behavior.
- Measure interrupt latency, scheduling latency, context-switch cost, jitter, stack use and relevant WCET.
- Define timing budgets per board and build profile; do not invent universal limits.
- Avoid unbounded allocation, unbounded locks and unpredictable work on critical paths.
- Document stack overflow, memory exhaustion, priority inversion and deadline-miss behavior.
- Use priority inheritance or document a justified alternative where needed.
- Do not label an observed maximum as a mathematical WCET bound without a defensible analysis.

## APIs and ABI

### Native API

Use the `nrt_` prefix consistently. Possible API families include `nrt_thread_*`, `nrt_mutex_*`, `nrt_sem_*`, `nrt_queue_*`, `nrt_timer_*`, `nrt_clock_*`, `nrt_mem_*`, `nrt_event_*`, `nrt_device_*`, and `nrt_trace_*`. These are naming conventions, not assertions that the functions already exist.

Public headers must document ownership, object lifetime, blocking behavior, ISR safety, timeout semantics and errors.

### POSIX compatibility

Define and document an explicit supported subset. Do not claim full POSIX or Linux compatibility without validation. Implement `fork()`/`exec()` only if the process model and target resource budget justify them.

### ABI safety

- Define calling convention, object layout, alignment, byte order assumptions, syscall numbering, error conventions and executable format for each target ABI.
- Use fixed-width types in externally visible structures and define size/versioning rules.
- Never expose kernel pointers or unstable internal structures in the public ABI.
- Validate syscall arguments, lengths, handles, permissions and user pointers before use.
- Make buffer ownership and object lifetime explicit.
- Add ABI compatibility checks to CI; define deprecation and support policies before calling an API stable.
- Do not make silent breaking changes to public headers, syscalls, boot formats or management APIs.

## Suggested repository layout

Adapt this outline to the real repository and build system. Do not add empty directories solely to match it.

```text
nexusrt/
├── CMakeLists.txt
├── Kconfig
├── README.md
├── VERSION
├── cmake/toolchains/
├── kernel/
│   ├── sched/  thread/  irq/  time/  sync/  ipc/
│   ├── mm/  syscall/  capability/  fault/  trace/  smp/
├── arch/
│   ├── arm/cortex_m/
│   ├── arm/cortex_r/
│   ├── arm/aarch64/
│   ├── x86_64/
│   └── riscv/
├── include/nrt/
├── include/nrt_abi/
├── hal/
├── drivers/
├── boot/
├── boards/
├── services/
├── net/
├── fs/
├── lib/
├── security/
├── tools/
│   ├── nrt_cli/  build/  debug/  trace/
│   ├── test_runner/  image_builder/  signer/  sbom/
├── sdk/
├── tests/
│   ├── unit/  kernel/  api/  security/  networking/
│   ├── fuzz/  stress/  timing/  hil/
├── docs/
└── ci/
```

### Dependency direction

- `kernel/` must not depend on `services/`, `net/`, or `tools/`.
- Architecture ports implement a small documented contract; they must not duplicate portable scheduler policy.
- Drivers use HAL and kernel interfaces rather than modifying unrelated internal structures.
- User-space services communicate via stable APIs, IPC, and defined service contracts.
- Developer tools consume public interfaces, manifests and build artifacts rather than private kernel structures.
- Test hooks must be excluded or restricted in production builds.

## CLI design

Keep commands discoverable and scriptable. Candidate command groups:

`nrt init`, `config`, `build`, `toolchain`, `target`, `flash`, `run`, `debug`, `test`, `trace`, `profile`, `doctor`, `docs`, `package`, `firmware`, `sbom`, `ci`, `deploy`, `device`, `fleet`, `service`, `sys`, `logs`, `metrics`, `net`, `security`, `update`, `version`.

Do not implement every command as a placeholder. Each shipped command must have help text, stable exit codes, useful diagnostics, input validation and tests. Prefer machine-readable output (for example JSON) where it helps automation. Destructive actions must be explicit and safely guarded.

## Networking and remote administration

- Keep networking and remote administration out of the kernel.
- Prefer a documented TCP/IP stack and explicit transport/service boundaries.
- Use TLS for network management where appropriate; validate certificates and identities correctly.
- Require authentication and authorization for remote control. Apply least privilege and rate limits.
- Provide auditable logs for security-sensitive management operations.
- Do not expose unauthenticated debug shells, default production credentials, or insecure management listeners.
- Make network services optional in small-footprint builds.

## Security and updates

- Secure boot and hardware-backed key storage are target-dependent; state when unavailable.
- Sign release artifacts and firmware; verify signatures before installation or execution where supported.
- Protect private signing keys; never commit secrets, credentials, private keys, or production tokens.
- Use staged updates and A/B slots or another recovery-safe design when hardware/storage permit.
- Verify update authenticity and integrity before activation; define rollback and interrupted-update behavior.
- Generate an SBOM for releases and record toolchain/build provenance where feasible.
- Threat-model trust boundaries, privilege transitions, boot, debug access, update, and remote management.
- Treat external input and IPC payloads as untrusted.
- Critical security findings block release until fixed or explicitly risk-accepted by the responsible maintainer with a documented rationale.

## Testing and CI

At minimum, build toward:

- Unit tests for portable kernel modules and libraries.
- API contract and ABI compatibility tests.
- Simulator/emulator tests where available.
- Hardware-in-the-loop tests for supported reference boards.
- Scheduler, synchronization, timeout and interrupt tests.
- Memory isolation and privilege-boundary tests on targets that support them.
- Fuzzing for parsers, syscall validation, IPC, image formats and network-facing interfaces.
- Stress, fault-injection, recovery and power-failure tests.
- Timing measurements with board, clock, compiler, optimization and test conditions recorded.
- Static analysis, formatting, compiler warnings, dependency/license checks and reproducible-build checks.
- Release tests for signing, SBOM, packaging, installation and rollback.

Never hide failing tests, weaken assertions merely to get a green build, or describe skipped tests as passing. Report exactly what ran, what failed, what was skipped and why.

## Build and code conventions

- Follow existing repository style. If none exists, prefer portable C for kernel/low-level code, strict compiler warnings, explicit integer widths and documented ownership.
- Keep architecture-specific code localized under `arch/` or board-specific directories.
- Avoid undefined behavior, unchecked arithmetic, unbounded stack allocations and implicit assumptions about alignment or endianness.
- Check return values from allocation, I/O, synchronization and hardware operations.
- Keep interrupt handlers short; defer noncritical work to threads/work queues.
- Use comments to explain invariants, concurrency rules and non-obvious hardware constraints, not to restate code.
- Do not introduce dependencies without explaining their licensing, footprint, maintenance and security impact.
- Never copy third-party code without checking its license and preserving required notices.
- Do not invent build commands. Inspect `README.md`, build files and CI workflows first.

## Documentation expectations

For each module, document purpose, public interfaces, invariants, concurrency/locking, error handling, configuration, supported targets, and tests. Record architecture decisions in ADRs.

Before stabilizing a reference platform, create an ADR covering at least:

- CPU/board and available privilege levels.
- MMU/MPU and memory map.
- Interrupt controller and timer source.
- Boot flow and firmware image format.
- Compiler, linker, debugger and toolchain versions.
- ABI, syscall boundary and executable format.
- Memory budget, stack sizing and timing objectives.
- Debug access and security assumptions.
- Validation plan and acceptance criteria.

## Development roadmap

Use these as planning milestones, not claims of completion:

- **M0 — Foundations:** repository/build conventions, coding rules, target manifest, reference-platform ADR, CI skeleton.
- **M1 — Kernel base:** boot, context switching, scheduler, clock/timers, synchronization, serial diagnostics.
- **M2 — Isolation:** syscall boundary, memory protection where supported, capabilities, user-space startup.
- **M3 — SDK/CLI:** cross-build, target configuration, tests, flashing, debugging and diagnostics.
- **M4 — Services/networking:** IPC contracts, network stack, logging, metrics and remote administration.
- **M5 — Security/update:** artifact signing, verified boot where supported, update/rollback, SBOM and threat model.
- **M6 — Second architecture:** porting contract, portability tests and board validation.
- **M7 — Release readiness:** performance/timing evidence, security review, docs, support policy and reproducible release pipeline.

## Definition of done

A change is complete only when applicable items are satisfied:

- [ ] Requirements and supported targets are clear.
- [ ] Interfaces, invariants and failure behavior are documented.
- [ ] Implementation follows dependency and trust-boundary rules.
- [ ] Tests cover normal operation, boundary cases and failure paths.
- [ ] Relevant build, test, static-analysis and formatting checks were run.
- [ ] No test result is misrepresented; skipped checks are disclosed.
- [ ] Public API/ABI changes are versioned and compatibility impact is described.
- [ ] Security, memory footprint and real-time impact are considered.
- [ ] Documentation and examples match the actual implementation.
- [ ] Limitations and follow-up work are recorded.

## Claude's response format for engineering tasks

For nontrivial changes, respond with:

1. **Plan** — concise scope and assumptions.
2. **Changes** — files/modules changed and design rationale.
3. **Validation** — exact commands/checks run and their actual results.
4. **Limitations** — hardware/toolchain gaps, skipped tests and remaining risks.
5. **Next step** — only if a concrete next action is useful.

Be direct, technical and precise. Distinguish implemented behavior from proposals, assumptions, mocks and future work.
