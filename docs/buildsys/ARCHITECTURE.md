# Proposed framework architecture

GNU Make owns one dependency graph. Bash handles short, checked shell steps. Python handles structured metadata, paths, archive processing and validation. Borrow Buildroot's small package files, OpenWrt's binary splits and OpenEmbedded's separation of native and target tools without requiring those systems.

```mermaid
flowchart LR
  E[Makefile.new] --> C[Platform and configuration]
  C --> R[Class and package registry]
  R --> G[Make rule graph]
  G --> H[Native tools]
  G --> D[Private target installs]
  D --> P[Python splitter and IPK writer]
  P --> F[Local feed]
  H --> O[Native opkg]
  F --> O
  O --> S[Staging for consumers]
  O --> T[Profile root]
  T --> I[Images]
```

## Source layout and initialization

```text
Makefile
Makefile.new
site.mk
builder/
buildsys/
    main.mk
    core/
        config.mk
        platform.mk
        toolchain.mk
        package.mk
        dependency.mk
        lifecycle.mk
        logging.mk
        help.mk
        checks.mk
    classes/
        generic.mk
        make.mk
        autotools.mk
        cmake.mk
        meson.mk
        kconfig.mk
    packaging/
        ipk.mk
        feed.mk
        opkg.mk
        split-package.py
    platforms/
        bp.mk
        qemuarm64.mk
        ub20.mk
    packages/
        expat/
            expat.mk
        dbus/
            dbus.mk
        zlib/
            zlib.mk
    profiles/
        minimal.mk
        development.mk
    images/
    tests/
```

1. Makefile.new sets help as default before including buildsys/main.mk. Keep Makefile and builder/ independent. Resolve project paths from the entry file. Require invocation from the project root initially.
2. core/config.mk loads trusted optional site.mk before filling defaults with ?=. Command line wins over normal site assignments. Record origins, reject conflicting platform and ABI settings and avoid expanding compiler queries during parsing. Do not import legacy rules. Isolate sites with side effects via an explicit empty site selection.
3. platform.mk selects one registered platform file. Default to native ub20 when no platform is selected. Select bp and qemuarm64 explicitly. toolchain.mk defines deferred probes. checks.mk validates compiler path, tuple, sysroot, linker, host utilities and source availability only for requested work. A host-only target must work without the cross SDK.
4. Load logging.mk, package.mk, dependency.mk and lifecycle.mk before classes. Include packaging/ipk.mk for archive rules, feed.mk for publication and opkg.mk for transactions. split-package.py maps private paths to binary owners. Load sorted package definitions, then the requested profile. Read all registrations before resolving producers. Validate names, graph and class methods, then emit rules and aliases. help.mk reads this registry. images/ depends on completed manifests. tests/ supplies independent fixtures.
5. Use real file prerequisites for content, order-only edges for directory creation and phony entry points for user commands. Keep target-specific context private to avoid propagation to common prerequisites. See [Package API](PACKAGE-API.md).

## Platform and toolchain selection

**Accepted design, pending implementation (ADR-021 through ADR-023).** APP_PLATFORM selects the product configuration and output namespace. Retire APP_BUILD from the v2 interface, including derived variables, validation and output paths. Two boards can use the same compiler while requiring different libraries, features or firmware.

| Selection | Primary build | Additional tools |
|---|---|---|
| Omitted with no site or environment selection, or explicit `ub20` | Native build on the current host | No required cross SDK or fixed architecture |
| `bp` | AArch64 Linux for BeaglePlay | Select a separate MCU compiler only for firmware that requires it |
| `qemuarm64` | AArch64 Linux for QEMU | Independent configuration and outputs |

Resolve APP_PLATFORM from command line, trusted site defaults and environment using normal GNU Make precedence. Apply the ub20 fallback only when undefined. Keep empty, unknown and multiple selections as errors. The name ub20 describes a build mode across host distributions. It carries no Ubuntu release or CPU requirement.

### Reuse the package rules

Native and cross builds share the same package definitions, lifecycle, dependency scheduling and private installation. For ub20 leave architecture and toolchain unset. Let upstream choose its native tools. Omit framework-injected compiler prefixes, target sysroot flags, Autotools `--host`, CMake toolchain files and Meson cross files. Preserve intentional native tool overrides. A native check can identify the selected host compiler and ABI without making GCC a package default. Keep ub20 products separate from internal bootstrap tools under `build-v2/host`.

### Named toolchains

The following variable names are **proposed**. A platform assigns a toolchain to each build role. A reusable toolchain definition carries its expected architecture, target environment and SDK settings. A prefix such as ARM identifies a configuration, so use distinct names when two SDKs target different ABIs on the same CPU family.

```makefile
# Shared definitions, with local paths supplied by trusted site settings
AARCH64_ARCH := aarch64
AARCH64_TARGET_OS := linux
AARCH64_TOOLCHAIN_PATH ?= $(BUILDSYS_ROOT)/tool/gcc-aarch64
AARCH64_CROSS_COMPILE ?= aarch64-linux-gnu-

# Illustrative bare-metal SDK only. Confirm the actual MCU and ABI first.
ARM_ARCH := arm
ARM_TARGET_OS := baremetal
ARM_CROSS_COMPILE ?= arm-none-eabi-

# platforms/bp.mk
PRIMARY_TOOLCHAIN := AARCH64
MCU_TOOLCHAIN := ARM

# platforms/qemuarm64.mk selects only PRIMARY_TOOLCHAIN := AARCH64.
# platforms/ub20.mk leaves both selectors unset.
```

Ordinary board packages inherit the primary selection. A firmware recipe opts into the MCU role. Resolve the selected prefix, compiler flags and sysroot privately for that recipe. Never export them globally or let them propagate to native prerequisites. Scope a generic CROSS_COMPILE override to the primary cross role. Use named overrides for auxiliary roles. Reject undeclared roles and missing required toolchains with the platform, role and expected compiler in the diagnostic.

Keep help, config and list probe-free. Check the primary toolchain by default and defer auxiliary probes until selected. Linux checks validate a Linux tuple, sysroot and link. A bare-metal probe needs its own tuple and compile test, with board-specific link validation when startup files and a linker script are available. Never require a Linux sysroot for MCU firmware. Treat firmware as a separate artifact that a board package can install as data.

### Output reuse

Partition products by platform and role, then validate ABI and configuration fingerprints within each partition. Include toolchain identity, source inputs, features and dependency closure in reuse decisions. Default to separate builds even when bp and qemuarm64 both select AARCH64. Any later cross-platform cache must prove identical inputs. Never share mutable work directories or staging roots based on CPU name.

## Output ownership

```text
build-v2/
    host/
        bin/
            opkg
        lib/
        include/
    qemuarm64/
        build/
        destdir/
        feed/
        staging/
        target/
        manifests/
        logs/
        images/
    bp/
        build/
        destdir/
        feed/
        staging/
        target/
        manifests/
        logs/
        images/
```

Host bin, lib and include hold native tools keyed by host tuple and bootstrap fingerprint. Within each platform reserve a separate generation per ABI (insert a digest directory below the platform when retaining several). Record tuple, CPU features, float ABI, endianness, libc, loader, SDK digest and ABI-affecting options. Refuse an incompatible active tree even if the package architecture string matches.

Within a generation, build/&lt;source&gt; holds writable copies and objects, destdir/&lt;source&gt; is a fresh private install, feed holds indexed archives, staging holds consumer roots and target holds profile roots. manifests records provenance, ownership and root snapshots. logs separates source and stage output. images contains only finalized artifacts and checksums. Never reuse ../build or legacy destdir. Hold a generation lock against cleanup. Validate canonical paths and a framework ownership marker, reject symlink escapes, empty paths, roots, shared directories and source trees. Package clean removes only its own scratch and stamps. Collect unreferenced generations separately after readers finish.

## Lifecycle and freshness

```mermaid
flowchart TD
  A[prepare] --> B[patch] --> C[resolve-build-dependencies]
  C --> D[install-staging-dependencies] --> E[configure]
  E --> F[compile] --> G[install-private-destdir]
  G --> H[split-packages] --> I[generate-ipks] --> J[update-feed]
  J --> K[install-staging]
  J --> L[install-target]
```

Resolve graph edges before execution. The resolve stage verifies the selected producer artifacts and records their digests. Independent producers may run while a consumer prepares. Configure waits for its own installed closure. Either final install is demand-driven. A plain package build ends at feed publication.

| Earliest invalid stage | Input or event | Recovery |
|---|---|---|
| prepare (.stamp_prepared) | sibling commit, submodules, dirty tracked or included untracked bytes, mode or symlink | snapshot again, exclude VCS and generated files by documented policy |
| patch (.stamp_patched) | ordered patch bytes or application options | replay from pristine snapshot |
| resolve and stage | feature, provider, host tool or dependency manifest changes | rebuild closure and replace consumer root |
| configure (.stamp_configured) | class, flags, SDK or staged content changes | recreate build directory and cached probes |
| compile (.stamp_built) | explicit rebuild | rerun compiler backend, then reinstall |
| private install (.stamp_installed) | install arguments or missing payload | install into empty temporary tree |
| split and generate (.stamp_packaged) | file map, revision, metadata or lost IPK | recompute owners and regenerate affected set |
| feed and roots | index, selected profile or overlay drift | publish complete snapshot and reconcile roots |

Compute canonical input manifests on every invocation, update files only on content change and chain stage keys through prior outputs. Include rule and helper versions. Verify expected files against output manifests before accepting stamps. Invalidate descendants before retry. Write stamps by rename after hooks and validation succeed. Record the feed generation consumed separately so unrelated publications do not dirty all consumers. Start conservatively by reconfiguring on any changed build dependency payload. Runtime-only changes refresh roots unless also used for compilation.

Use fail-fast recipes, pipefail for logged pipelines and preserve the failing exit code. Report platform, package, stage, log and retry command. Discard interrupted temporary installs, quarantine damaged databases and retain last good published generations. Never stamp a failed stage.

## Parallel execution

Use the parent jobserver and recursive `+$(MAKE)`. Project recursion must specify `-f Makefile.new`. Upstream Make receives its own directory and Makefile. Avoid shell loops that hide prerequisites. Use jobserver-aware backends where verified, otherwise bound nested tools to one worker or an explicit coordinated budget. Serialize writers per source, feed and root across independent invocations. Finish producer work before locking a root. Pin a feed snapshot and release its writer lock before installation. See [IPK design](IPK-DESIGN.md).
