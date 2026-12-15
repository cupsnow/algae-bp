# algae-bp builder handoff

**Phase 1 in progress.** The root Makefile remains the production entry point. Currently `help`, `config`, `list` and `check` are implemented in Makefile.new. No v2 package, tool or image has been built here.

The goal is to make a build explainable from its inputs. Today a previously extracted library can silently satisfy configure. In the proposed system GNU Make builds the declared producers, Python splits each private install into IPKs and native opkg installs a recorded closure into each offline root. The same runtime archive reaches the compiler and the device. A developer can trace a file back to a package, revision and source tree.

A platform can declare several processor roles. The proposed builder schedules a package instance for each requested platform, role and source combination. One zlib definition can supply Linux libraries through `zlib@primary` and MCU development files through `zlib@mcu`, with independent toolchains, IPKs and staging. For example, the proposed parallel command is `make -f Makefile.new APP_PLATFORM=bp -j8 zlib@primary zlib@mcu`. The `zlib` alias selects primary.

## Reading order

1. [Existing builder](EXISTING-BUILDER.md) locates the current rules and pitfalls.
2. [Architecture](ARCHITECTURE.md) defines initialization and rebuild boundaries.
3. [Roles and instances](ROLES-AND-INSTANCES.md) walks through parallel zlib builds and firmware transfer.
4. [Decisions](DECISIONS.md) separates commitments from experiments.
5. [Package API](PACKAGE-API.md) shows how to register a producer.
6. [IPK design](IPK-DESIGN.md) follows outputs into isolated installation roots.
7. [Migration](MIGRATION.md) maps commands and tracks ports.
8. [Roadmap](ROADMAP.md) defines phase gates.
9. [Testing](TESTING.md) gives the evidence required at each gate.
10. [Codex handoff](CODEX-HANDOFF.md) starts a fresh engineering session.

## Developer quick start

Today, check `git status --short --branch`, read the handoff and inventory sibling sources. Leave local site settings alone. Run the [configuration tests](TESTING.md) without an SDK. Before migrating groups of packages, prove native opkg → Expat → D-Bus on qemuarm64, including an edit and a clean target reconstruction.

Run from the repository root. Each example is independent. Set APP_PLATFORM explicitly for a consistent platform across invocations.

### Information

**Planned change** — [ADR-021 through ADR-023](DECISIONS.md#accepted-direction) retire APP_BUILD, default unspecified builds to native ub20 and allow boards to select multiple toolchains. See [platform selection](ARCHITECTURE.md#platform-and-toolchain-selection). Until implemented, specify `APP_PLATFORM=ub20` for native work and `APP_PLATFORM=bp` for BeaglePlay.

**Current prototype.** The default goal is `help`. Select `bp` (default), `qemuarm64` or `ub20` with APP_PLATFORM. GNU Make loads trusted local `site.mk` before defaults. Use `SITE_MK=path` to select another file or `SITE_MK=` to skip it. Command-line assignments take precedence over ordinary site settings. The configuration report shows GNU Make origins and prints CROSS_COMPILE literally to avoid running deferred compiler probes.

```bash
make -f Makefile.new help
make -f Makefile.new config
make -f Makefile.new check
make -f Makefile.new list
```

### Toolchain check

Run `make -f Makefile.new APP_PLATFORM=qemuarm64 check` to query GCC, verify the Linux target tuple, source directory, sysroot and linker, and compile and link a disposable C program. No target program runs. The check stops at the first failed prerequisite. It does not validate individual package sources or bootstrap tools.

- For bp and qemuarm64, set `CROSS_COMPILE` to an absolute prefix or a prefix on the SDK search path or PATH. With no prefix, the check requires one `*-gcc` under `TOOLCHAIN_PATH` or its bin directory. The default SDK is `tool/gcc-aarch64`. Legacy `AARCH64_TOOLCHAIN_PATH` and `AARCH64_CROSS_COMPILE` supply defaults.
- For ub20, use native gcc on PATH. The native sysroot defaults to / when GCC reports an empty value.
- Set `TOOLCHAIN_SYSROOT` to override the compiler's sysroot. Cross checks require an existing absolute directory distinct from the host root.

### Package development

These examples and the subsequent package and image commands are proposed.

```bash
make -f Makefile.new expat
make -f Makefile.new expat-prepare
make -f Makefile.new expat-configure
make -f Makefile.new expat-build
make -f Makefile.new expat-ipk
make -f Makefile.new expat-install-staging
make -f Makefile.new expat-install-target
```

### Incremental development

```bash
make -f Makefile.new expat-clean
make -f Makefile.new expat-rebuild
make -f Makefile.new expat-reconfigure
make -f Makefile.new expat-info
```

### Dependency inspection

```bash
make -f Makefile.new dbus-depends
make -f Makefile.new dbus-rdepends
make -f Makefile.new depgraph
```

### Package infrastructure

```bash
make -f Makefile.new feed-index
make -f Makefile.new staging-list
make -f Makefile.new target-list
```

### Platform and image builds

```bash
make -f Makefile.new APP_PLATFORM=qemuarm64 expat
make -f Makefile.new APP_PLATFORM=qemuarm64 dbus
make -f Makefile.new APP_PLATFORM=qemuarm64 PROFILE=minimal rootfs
make -f Makefile.new APP_PLATFORM=qemuarm64 dist
```

### Parallel and verbose builds

```bash
make -f Makefile.new -j8 dbus
make -f Makefile.new V=1 dbus
```
