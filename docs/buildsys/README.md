# algae-bp builder handoff

**Phase 0 · design only.** The root Makefile remains the production entry point. The commands below describe a future interface. No v2 package, tool or image has been built here.

The goal is to make a build explainable from its inputs. Today a previously extracted library can silently satisfy configure. In the proposed system GNU Make builds the declared producers, Python splits each private install into IPKs and native opkg installs a recorded closure into each offline root. The same runtime archive reaches the compiler and the device. A developer can trace a file back to a package, revision and source tree.

## Reading order

1. [Existing builder](EXISTING-BUILDER.md) locates the current rules and pitfalls.
2. [Architecture](ARCHITECTURE.md) defines initialization and rebuild boundaries.
3. [Decisions](DECISIONS.md) separates commitments from experiments.
4. [Package API](PACKAGE-API.md) shows how to register a producer.
5. [IPK design](IPK-DESIGN.md) follows its output into two roots.
6. [Migration](MIGRATION.md) maps commands and tracks ports.
7. [Roadmap](ROADMAP.md) defines phase gates.
8. [Testing](TESTING.md) gives the evidence required at each gate.
9. [Codex handoff](CODEX-HANDOFF.md) starts a fresh engineering session.

## Developer quick start

Today, check `git status --short --branch`, read the handoff and inventory sibling sources. Leave local site settings alone. Start with Phase 1 help and configuration on a machine without a compiler. Before migrating groups of packages, prove native opkg → Expat → D-Bus on qemuarm64, including an edit and a clean target reconstruction.

Once implemented, run from the repository root. Each example is independent. Set APP_PLATFORM explicitly for a consistent platform across invocations.

### Information

```bash
make -f Makefile.new help
make -f Makefile.new config
make -f Makefile.new check
make -f Makefile.new list
```

### Package development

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
make -f Makefile.new PROFILE=minimal rootfs
make -f Makefile.new APP_PLATFORM=qemuarm64 dist
```

### Parallel and verbose builds

```bash
make -f Makefile.new -j8 dbus
make -f Makefile.new V=1 dbus
```
