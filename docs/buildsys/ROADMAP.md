# Implementation roadmap

Track each implementation gate against the [regression plan](TESTING.md) and [migration queue](MIGRATION.md). Record the revision, environment and evidence next to completed work. The role and instance contracts are design changes. Existing prototype evidence follows below.

## Phase 0 — Analysis and documentation

**Documentation prepared** · Requires a pinned checkout. Deliver reviewed baseline and design.

- [x] Inspect current repository.
- [x] Record baseline architecture.
- [x] Create the complete handoff documentation package.
- [x] Record architectural decisions.
- [x] Identify unresolved technical questions.

**Exit gate** — All buildsys documents link and agree with the inspected revision.

**Risk and rollback** — stale facts. If observed, correct references before coding.

## Phase 1 — Framework foundation

**In progress** · The prototype began from handoff `fb09c15b0e`. Deliver role-aware configuration, synthetic package instances and a native tool manifest.

- [x] Independent Makefile.new entry point.
- [x] Configuration loading.
- [x] Platform registration.
- [x] Toolchain discovery.
- [ ] Logging and help.
- [ ] Directory management.
- [ ] Native host tools.
- [ ] Native opkg bootstrap.

### Phase 1A — Platform model

- [ ] Apply ADR-021 through ADR-023. Retire APP_BUILD in v2, preserve legacy and default an undefined platform to native ub20.
- [ ] Declare flat roles and map named toolchains. Validate only the selected role's compiler, tuple and SDK.
- [ ] Verify primary-only configuration without an auxiliary SDK and probe-free help, config and list.

### Phase 1B — Execution context isolation

- [ ] Separate host bootstrap and product contexts. Add role and ABI paths, guarded ownership, logging and configuration inspection.
- [ ] Verify that host and role compiler flags, sysroots, linker inputs and pkg-config paths stay isolated.

### Phase 1C — Package instance foundation

- [ ] Register source definitions, supported roles and available instances. Emit explicit qualified targets and primary aliases.
- [ ] Validate requested role names, collisions and unavailable instances.
- [ ] Build a small fixture library for two synthetic roles in parallel. Verify separate directories, compiler traces and stamps.

### Phase 1D — Host infrastructure

- [ ] Bootstrap native opkg and isolate its host dependencies under the host fingerprint.
- [ ] Verify parser and solver selection, archive compatibility and confined offline writes in disposable roots.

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

**Exit gate** — probe-free discovery, validated role contexts, concurrent fixture instances and a confined native opkg probe.

**Risk and rollback** — host contamination. If observed, disable bootstrap and retain discovery tests.

## Phase 2 — Role-aware package lifecycle

**Planned** · Requires Phase 1 acceptance.

- [ ] Implement instance-scoped lifecycle stages, content manifests, stamps and private DESTDIR.
- [ ] Register role-scoped binaries, resolve typed dependency closures and schedule artifact producers.
- [ ] Generate IPKs and publish immutable feeds. Install staging and runtime closures into separately locked offline roots.

**Exit gate** — synthetic fixtures prove closure isolation, invalidation, role-aware archives, two independent offline databases and cross-role artifact propagation. Failed publication retains the last complete snapshot.

## Phase 3 — Initial Linux package proof

**Planned** · Requires Phase 2 acceptance. Expat precedes D-Bus.

- [ ] Build Autotools Expat, publish runtime and development IPKs and stage expat-dev with its exact runtime.
- [ ] Cross-build Meson D-Bus against staged Expat. Publish its split and install dbus into an empty qemuarm64 root, verifying automatic Expat and the absence of development files.
- [ ] Record all [fourteen Linux acceptance checks](TESTING.md#qemuarm64-acceptance-record).

## Phase 4 — Multi-role proof of concept

**Planned** · Use the [zlib reference definition](ROLES-AND-INSTANCES.md#register-zlib-once).

- [ ] Build zlib@primary and zlib@mcu in parallel using a verified MCU SDK and ABI.
- [ ] Inspect separate IPKs and install zlib-dev into independent staging roots with native opkg.
- [ ] Build and export MCU firmware, package it in a Linux firmware IPK and verify its checksum and ownership in a disposable Linux root.

**Exit gate** — real library and firmware evidence alongside the fixture tests. If the MCU SDK is unavailable, record real integration as pending and keep the fixture evidence available for subsequent independent work.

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
