# Proposed framework architecture

GNU Make owns one dependency graph. Bash handles short, checked shell steps. Python handles structured metadata, paths, archive processing and validation. Borrow Buildroot's small package files, OpenWrt's binary splits and OpenEmbedded's separation of native and target tools without requiring those systems.

See [Roles and instances](ROLES-AND-INSTANCES.md) for the zlib walkthrough and [Package API](PACKAGE-API.md) for registration and dependency rules.

```mermaid
flowchart LR
  P[Platform] --> R[Primary role]
  P --> M[Auxiliary role]
  P --> I[Product image policy]
  R --> A[AArch64 Linux toolchain]
  M --> U[Auxiliary SDK]
  R --> G[Primary instances]
  M --> F[Auxiliary instances]
  G --> I
  F -->|declared artifact| G
  H[Native host context] -->|host tools| G
  H -->|host tools| F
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
    toolchains/
        aarch64.mk
        arm-none-eabi.mk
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

### Named toolchains and flat roles

A role names an execution context. The platform declares primary and any auxiliaries, role-to-toolchain mappings, ABI flags, SDK and linker settings, and capabilities for development staging, runtime installation, rootfs and artifact production. Derive capabilities from the declared environment. For example, a bare-metal role can support static libraries, development IPKs and firmware exports with only a staging root. The primary Linux role can also support shared libraries and rootfs installation.

```makefile
# buildsys/toolchains/aarch64.mk
AARCH64_ARCH := aarch64
AARCH64_TARGET_OS := linux
AARCH64_TOOLCHAIN_PATH ?= $(BUILDSYS_ROOT)/tool/gcc-aarch64
AARCH64_CROSS_COMPILE ?= aarch64-linux-gnu-

# buildsys/toolchains/arm-none-eabi.mk (illustrative SDK)
ARM_NONE_EABI_ARCH := arm
ARM_NONE_EABI_TARGET_OS := baremetal
ARM_NONE_EABI_TOOLCHAIN_PATH ?= $(BUILDSYS_ROOT)/tool/gcc-arm
ARM_NONE_EABI_CROSS_COMPILE ?= arm-none-eabi-

# buildsys/platforms/bp.mk (illustrative MCU mapping)
PLATFORM_ROLES := primary mcu
ROLE_primary_TOOLCHAIN := AARCH64
ROLE_mcu_TOOLCHAIN := ARM_NONE_EABI

# buildsys/platforms/qemuarm64.mk
PLATFORM_ROLES := primary
ROLE_primary_TOOLCHAIN := AARCH64

# buildsys/platforms/ub20.mk
PLATFORM_ROLES := primary
# Implicit native compiler.
```

The AArch64 path and executable convention exist in the checkout. The ARM path also occurs in legacy tool discovery, which does not establish a bare-metal SDK there. The legacy BeaglePlay U-Boot recursion mentions R5 and A53 configurations. Verify the intended auxiliary execution environment, toolchain tuple, CPU, SDK and linker ABI before adopting the example.

```makefile
# Hypothetical platform sharing one SDK across two auxiliary processors
PLATFORM_ROLES := primary mcu0 mcu1
ROLE_primary_TOOLCHAIN := AARCH64
ROLE_mcu0_TOOLCHAIN := ARM_NONE_EABI
ROLE_mcu1_TOOLCHAIN := ARM_NONE_EABI
ROLE_mcu0_CFLAGS := -mcpu=cortex-m4 -mthumb
ROLE_mcu1_CFLAGS := -mcpu=cortex-m7 -mthumb
```

The shared compiler still produces different objects under these CPU settings. Role identities and their ABI fingerprints stay independent. Keep the registry flat and probe only requested roles. Help, config and list report declarations without probing. Linux checks validate tuple, sysroot and linking. Bare-metal checks use an SDK-specific tuple, object ABI and compile check, adding a link test when startup files and a linker script are available.

### Configuration precedence

Resolve an input in descending priority from command line, trusted site assignments, allowlisted environment, declared defaults. Use normal Make origin semantics without `-e`. Keep site files trusted and defer expansion of compiler probes until use. Apply field-specific defaults from package, role and toolchain as defined by the [package API](PACKAGE-API.md#variable-resolution). Compose toolchain, role and effective package flags in that order, with framework-owned sysroot and search controls enforced separately.

Scope generic CROSS_COMPILE and legacy generic SDK path/sysroot compatibility knobs to the primary cross role. Named toolchain inputs apply to every role selecting that definition unless a schema-approved role override supplies the field. A primary generic override is applied after named defaults and affects primary only, even for a shared toolchain. Where two explicit aliases at the same precedence set the same effective field differently, fail with their origins. Higher-priority explicit inputs win over lower-priority defaults. Reject contradictory explicit architecture, tuple, compiler or ABI settings even across distinct fields. Native product and bootstrap contexts accept intentional native tools through their own scoped configuration.

## Output ownership

```text
build-v2/
    host/<host-fingerprint>/
        bin/ lib/ include/ build/ manifests/
    bp/
        primary/<abi>/
            build/zlib/<input-key>/
            destdir/zlib/<input-key>/
            staging/<consumer>/<closure-key>/
            target/<profile>/<generation>/
            feed/<generation>/
            manifests/ logs/
        mcu/<abi>/
            build/zlib/<input-key>/
            destdir/zlib/<input-key>/
            staging/<consumer>/<closure-key>/
            feed/<generation>/
            artifacts/sensor-fw/<input-key>/
            manifests/ logs/
        images/<generation>/
    qemuarm64/primary/<abi>/
        build/ destdir/ staging/ target/ feed/ manifests/ logs/
    ub20/primary/<abi>/
        build/ destdir/ staging/ target/ feed/ manifests/ logs/
```

Use toolchain identity, tuple, CPU, float ABI, endianness, libc, loader and relevant SDK and options to calculate the role ABI fingerprint. Within each role and ABI, physical build keys additionally include source bytes, features, recipe and class changes, configuration, dependency content and relevant environment. Mutable source snapshots, logs, stamps and private installs belong to the keyed instance. Source snapshots may share immutable bytes. Default to separate platform builds even with the same SDK. Reuse an immutable result only when compatibility and all relevant inputs match.

Consumer roots and their package databases are independent. Reuse a pinned immutable staging generation only if the SDK base and full dependency closure match. Image generations reference finalized primary root and auxiliary artifacts by manifest. Never use the legacy build or staging tree as a fallback.

Use generation pins and locks to synchronize readers, writers and cleanup. Lock an instance lifecycle against other invocations of the same key and serialize feed promotion and opkg writes per namespace or root. Clean only the selected instance's owned scratch and stamps under canonical paths and an ownership marker. Reject empty paths, symlink escapes, source trees and shared directories. Garbage-collect unreferenced immutable outputs separately after pins expire.

## Lifecycle and freshness

```mermaid
flowchart TD
  A[prepare] --> B[patch] --> C[resolve-build-dependencies]
  C --> D[install-staging-dependencies] --> E[configure]
  E --> F[compile] --> G[install-private-destdir]
  F --> X[Publish declared artifacts]
  G --> H[split-packages] --> I[generate-ipks] --> J[update-feed]
  J --> K[install-staging]
  J --> L[install-target]
```

Resolve graph edges before execution. The resolve stage verifies the selected producer artifacts and records their digests. Independent producers may run while a consumer prepares. Configure waits for its own installed closure. Either final install is demand-driven. A plain instance goal ends at feed publication plus publication of declared artifacts. Required staging for its own build is implicit. Developer staging and runtime installation are explicit.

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

```mermaid
flowchart LR
  C[Common source edit] --> L["zlib@primary"]
  C --> M["zlib@mcu"]
  P[Primary compiler or options change] --> L
  A[MCU compiler or options change] --> M
  L -->|changed build inputs| D["linux-app@primary"]
  M -->|changed build inputs| F["sensor-fw@mcu"]
  S[Firmware source edit] --> F
  F -->|changed export checksum| X["sensor-firmware@primary"]
  H[Host generator change] -->|declared consumers| F
```

Common package settings affect every instance that inherits them. Role-only settings affect that role and the consumers reached by changed content. Application edits affect the application and its downstream consumers. Clean, rebuild and reconfigure operate on the selected instance while other roles retain their stamps. Chain stage manifests and pin feed snapshots as described above.

## Parallel execution

Use the parent jobserver and recursive `+$(MAKE)`. Project recursion must specify `-f Makefile.new`. Upstream Make receives its own directory and Makefile. Avoid shell loops that hide prerequisites. Use jobserver-aware backends where verified, otherwise bound nested tools to one worker or an explicit coordinated budget. Serialize writers per instance, feed and root across independent invocations. Finish producer work before locking a root. Pin a feed snapshot and release its writer lock before installation. See [IPK design](IPK-DESIGN.md).

GNU Make target-specific values normally propagate to prerequisites. A shared prerequisite can inherit the first caller’s context under parallel scheduling. Emit qualified prerequisites and bind compiler values privately to the real recipe targets, with explicit environments for child processes. Never switch role by exporting global compiler or pkg-config state.
