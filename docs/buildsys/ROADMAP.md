# Implementation roadmap

Phase 0 covers analysis only. All implementation gates are open. Work in small commits, record revision, environment and evidence next to each completed item and update the [migration queue](MIGRATION.md). Never infer acceptance from a checked task alone.

Start Phase 1 with three reviews. First land the help-only entry and precedence fixtures. Then add platform validation, lazy compiler probes and guarded output creation. Finally isolate native tools and prove the opkg bootstrap using disposable roots. Introduce only the class features needed for Expat and Meson D-Bus before Phase 5.

## Phase 0 — Analysis and documentation

**Documentation prepared** · Requires a pinned checkout. Deliver reviewed baseline and design.

- [x] Inspect current repository.
- [x] Record baseline architecture.
- [x] Create the complete handoff documentation package.
- [x] Record architectural decisions.
- [x] Identify unresolved technical questions.

**Exit gate** — All ten documents link and agree with the inspected revision.

**Risk and rollback** — stale facts. If observed, correct references before coding.

## Phase 1 — Framework foundation

**In progress** · Based on handoff `fb09c15b0e`. Deliver standalone configuration report and native tool manifest.

- [x] Independent Makefile.new entry point.
- [x] Configuration loading.
- [x] Platform registration.
- [x] Toolchain discovery.
- [ ] Logging and help.
- [ ] Directory management.
- [ ] Native host tools.
- [ ] Native opkg bootstrap.

### Next review — platform model

The evidence below describes the earlier bp-default prototype. Revalidate discovery after applying [the revised design](ARCHITECTURE.md#platform-and-toolchain-selection).

- [ ] Remove APP_BUILD and its conflict tests from v2. Keep the legacy builder intact.
- [ ] Default an unspecified platform to ub20 and exercise implicit native tools.
- [ ] Declare named primary and auxiliary toolchains and scope probes by role.
- [ ] Run [platform regression cases](TESTING.md#platform-model-regressions) before implementing guarded output directories and logging.

### First review evidence

GNU Make 4.4.1 and Python 3.14.4 on Linux, branch `buildsys/phase1`.

- `python3 buildsys/tests/test_config.py -v` passed all six tests. The isolated copy has no legacy Makefile or SDK. Tests cover empty PATH, deferred compiler expressions, unchanged fixture contents, phony goals, platform defaults, site selection, command-line precedence, invalid platforms, APP_BUILD conflicts and working directory errors.
- `make -f Makefile.new help config list` passed with the local site file and default bp. Explicit bp, qemuarm64 and ub20 configuration reports passed with the site disabled.
- Local inventory for later probes includes `tool/gcc-aarch64/bin/aarch64-linux-gnu-gcc`, libexpat `ac140c2d`, dbus `1d58afc` and opkg `6a3ce19`. These are observations, not dependency pins or build results.

### Second review evidence

Based on `4ef7c630c9`, using the same Linux environment as the first review.

- `python3 buildsys/tests/test_config.py -v` passed 14 tests, including missing and ambiguous compilers, deferred site queries, prefix overrides, wrong tuples, sysroot escapes to /, missing sources, missing linker and failed linking.
- `make -f Makefile.new APP_PLATFORM=qemuarm64 check` and the bp equivalent compiled and linked against the local aarch64-linux-gnu SDK. ub20 passed with native x86_64-linux-gnu GCC. No target binaries ran.
- `make -f Makefile.new SITE_MK= APP_PLATFORM=bp CROSS_COMPILE=/usr/bin/ check` correctly rejected the host tuple.

Help is available. Logging, guarded directories and native bootstrap remain open. No packages have migrated. Use the original Makefile for production work.

**Exit gate** — help works without SDK, check diagnoses missing tools, native opkg passes confined probe.

**Risk and rollback** — host contamination. If observed, disable bootstrap and retain discovery tests.

## Phase 2 — Package infrastructure

**Planned** · Requires Phase 1 acceptance. Deliver fixture producer and offline databases.

- [ ] Generic package lifecycle.
- [ ] Package registration.
- [ ] Lifecycle stamps.
- [ ] Private DESTDIR installation.
- [ ] IPK generation.
- [ ] Package splitting.
- [ ] Local feed generation.
- [ ] Offline package installation.

**Exit gate** — one build yields disjoint binaries and two independently verified roots.

**Risk and rollback** — partial publication. If observed, select previous snapshot and discard scratch roots.

## Phase 3 — Expat proof of concept

**Planned** · Requires Phase 2 acceptance. Deliver indexed Expat family.

- [ ] Build Expat.
- [ ] Generate runtime and development IPKs.
- [ ] Install expat-dev into staging.
- [ ] Validate matching runtime installation.

**Exit gate** — a request for expat-dev alone pulls its exact runtime and links a sample.

**Risk and rollback** — legacy prefix leakage. If observed, remove registration and inspect private payload.

## Phase 4 — D-Bus dependency proof of concept

**Planned** · Requires Phase 3 acceptance. Deliver qemuarm64 integration report.

- [ ] Build D-Bus using opkg-installed Expat dependencies.
- [ ] Generate D-Bus IPKs.
- [ ] Install D-Bus into a clean target root.
- [ ] Verify automatic Expat installation.

**Exit gate** — all fourteen checks in Testing have recorded evidence.

**Risk and rollback** — undeclared dependencies. If observed, revert D-Bus port and repeat Expat gate.

## Phase 5 — Generalize build classes

**Planned** · Requires Phase 4 acceptance. Deliver class fixtures and dependency diagnostics.

- [ ] Complete Autotools support.
- [ ] Complete Make support.
- [ ] CMake support.
- [ ] Meson support.
- [ ] Dependency scheduling.
- [ ] Incremental builds.
- [ ] Parallel execution.
- [ ] Native host packages.

**Exit gate** — serial and parallel builds agree and no-op repeats skip work.

**Risk and rollback** — macro expansion or racing writers. If observed, disable failing class and restore tested methods.

## Phase 6 — Root filesystem generation

**Planned** · Requires Phase 5 acceptance. Deliver profile manifests and images.

- [ ] Rootfs profiles.
- [ ] Base filesystem handling.
- [ ] Package manifests.
- [ ] Clean target reconstruction.
- [ ] Image generation.

**Exit gate** — fresh repeated profiles match and no host paths leak.

**Risk and rollback** — overlay collisions. If observed, restore prior profile and image.

## Phase 7 — User-space package migration

**Planned** · Requires Phase 6 acceptance. Deliver reviewed package batches.

- [ ] Fundamental libraries
- [ ] Compression libraries
- [ ] System utilities
- [ ] Filesystem utilities
- [ ] Networking
- [ ] Graphics and multimedia
- [ ] Applications

**Exit gate** — each inventory row has split, ABI and platform evidence before promotion.

**Risk and rollback** — feature drift. If observed, withdraw affected batch with consumers.

## Phase 8 — BSP migration

**Planned** · Requires Phase 7 acceptance. Deliver board boot sets.

- [ ] ARM Trusted Firmware
- [ ] OP-TEE
- [ ] U-Boot
- [ ] Linux kernel
- [ ] Kernel modules
- [ ] Device trees
- [ ] Firmware
- [ ] Board-specific components
- [ ] Bootable images

**Exit gate** — matching kernel, modules and DT boot on QEMU where applicable and BeaglePlay hardware.

**Risk and rollback** — unbootable media. If observed, retain known-good boot media and revert board selection.

## Phase 9 — Final transition

**Planned** · Requires Phase 8 acceptance. Deliver default entry and rollback runbook.

- [ ] Compatibility verification.
- [ ] Compare generated artifacts.
- [ ] Validate QEMU and physical hardware.
- [ ] Update documentation.
- [ ] Update CI.
- [ ] Switch the default builder.
- [ ] Retain legacy rollback support.
- [ ] Retire the old implementation after successful validation.

**Exit gate** — CI, users and board owners confirm parity and rollback drill succeeds before retirement.

**Risk and rollback** — script incompatibility. If observed, restore prior entry point and matching release artifacts.

Use the [test matrix](TESTING.md) for evidence and [decision records](DECISIONS.md) when changing a gate.
