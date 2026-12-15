# Proposed IPK and offline installation design

The unit of compilation is a platform, role and source package instance. The unit of installation is a versioned binary package. Build once per input identity, install privately and keep the payload intact while computing the split. See [existing trial](EXISTING-BUILDER.md) for the limited runtime baseline.

```mermaid
flowchart LR
  A["expat@primary"] --> B[One private DESTDIR]
  B --> C[expat]
  B --> D[expat-dev]
  B --> E[expat-staticdev]
  B --> F[expat-dbg]
  B --> G[expat-doc]
  B --> H[expat-tools]
```

## Split policy

Walk with lstat, store paths relative to the target root, reject traversal and never follow payload links on the host. Apply explicit B_FILES first, then these defaults. Expand library patterns for lib, usr/lib, lib64, usr/lib64 and validated multiarch subdirectories. A more specific category wins over a general executable or library rule.

| Pattern or evidence | Default owner |
|---|---|
| usr/include/**, usr/lib/pkgconfig/**, usr/share/pkgconfig/**, usr/lib/cmake/** | -dev |
| usr/lib/lib*.so.* including SONAME links | runtime |
| usr/lib/lib*.so linker symlink | -dev |
| real unversioned shared object, plugin loaded by path | runtime after explicit review |
| usr/lib/*.a | -staticdev |
| usr/bin/**, usr/sbin/**, bin/**, sbin/** | runtime, opt in to -tools for optional utilities |
| etc/** and declared runtime data | runtime, enumerate editable configuration |
| usr/share/doc/**, usr/share/man/** | -doc |
| usr/lib/debug/** including .build-id, separate debug files | -dbg |

For libexpat.so → libexpat.so.1 → real object, check that the latter two ship together and the first resolves after the exact runtime dependency is installed. Model absolute links relative to the offline root. Keep hardlink groups together or fail with both owners. Shared directories require consistent metadata. Fail duplicate non-directory owners, ambiguous overrides, unmatched files, undeclared outputs and empty declared packages. Explicitly disable absent optional outputs. Review .la files for removal. Record modes, numeric UID/GID and link targets in a sorted manifest before archive creation. Use a controlled ownership map for unprivileged builds. Reject unexpected setuid bits and unsupported capabilities.

## Graph contract

```mermaid
flowchart TD
  A[Source and feature declarations] --> B[Make producer map]
  H[Native tools] --> B
  B --> C[Build missing IPKs]
  C --> D[Indexed feed snapshot]
  D --> E[opkg binary resolution]
  E --> F[Installed versions and file owners]
```

Use the [role-scoped producer registry](PACKAGE-API.md#dependency-resolution). Expand enabled options before graph checks and validate the selected closure. Reject binary cycles initially pending solver tests. Make schedules producers for all possible selected runtime requirements before an install, including same-source siblings without adding self-build edges. Keep runtime edges separate from compile prerequisites. Compare opkg's installed result with the expected closure and reject unexpected substitutions.

For missing archives, schedule the producer even when a packaging stamp remains. Never let a solver reach out to a public feed. A changed development header, link library, native generator or selected build provider invalidates consumer configure. A runtime-only update with unchanged compile inputs requires root reconciliation and ABI validation. Extract DT_NEEDED and SONAME using cross readelf without executing target code. Compare with explicit dependencies and a small base allowlist. Report dlopen modules separately. For a SONAME break, require a new compatible provider or coordinated rebuild and prevent mixed generations.

## Native bootstrap gate

1. Pin sibling opkg, libarchive, zlib and optionally libsolv revisions and record their CMake options. Inspect the exact checkout for solver selection, compression, download backend, intercepts and generated configuration. The current target rules cannot establish a native dependency list.
2. In a clean host environment clear cross variables and target pkg-config paths. Build native zlib first, then gzip-capable libarchive and, if selected, native libsolv against that zlib. Install directly into the absolute build-v2/host/<host-fingerprint> prefix using the native compiler, CMake prefix search and private host pkg-config paths. Disable unneeded codecs, signing and network features where supported. Inspect configure logs for accidental optional dependencies and record required external programs.
3. Build native opkg against this prefix without any target stage. Prefer the internal solver only if available and it passes exact-version, provider, conflict and upgrade tests. Otherwise pin libsolv. Inspect the cache, link command, ELF interpreter and linked libraries. Static linkage may hide the solver from dynamic dependency listings.
4. Invoke host/bin/opkg by absolute path. Scope PATH and native library lookup to the wrapper. Record version, help output and feature probes. Permit a system binary only with a matched tested fingerprint. No bootstrap component may require an IPK install. Cross-built opkg remains an optional profile package.

**Pending confinement gate.** The sibling opkg at `6a3ce19` has `-f` and `-o` in its argument table. A preexisting `tool/bin/opkg` is available. Treat its provenance and the following transaction behavior as unverified until the Phase 1D bootstrap and disposable two-package test. Check -f, -o, update, list-installed, file transport, status paths, dependency operators and scripts. Reject any implementation that writes outside controlled directories. Do not assume offline mode prevents script execution.

```bash
"$HOST_DIR/bin/opkg" --version
"$HOST_DIR/bin/opkg" --help
# Proposed only after confinement and parser checks
"$HOST_DIR/bin/opkg" -f staging.conf -o "$STAGING_DIR" update
"$HOST_DIR/bin/opkg" -f staging.conf -o "$STAGING_DIR" install expat-dev
"$HOST_DIR/bin/opkg" -f target.conf -o "$TARGET_DIR" update
"$HOST_DIR/bin/opkg" -f target.conf -o "$TARGET_DIR" install dbus
```

## Archive and feed publication

Use ar members debian-binary (2.0 plus newline), control.tar.gz and data.tar.gz. Include control and optional conffiles in the first tar and target-relative files in the second. Sort recursively, normalize ownership and timestamps to SOURCE_DATE_EPOCH, suppress gzip name/time variability and use deterministic ar headers. Compare two clean builds. Example proposed control stanza follows.

```text
Package: expat-dev
Version: 2.9.0-r7
Architecture: qemuarm64
Maintainer: algae-bp
Description: Expat development files
Depends: expat (= 2.9.0-r7)
```

Emit checked Provides and Conflicts as needed. Store license, input digest, source revision, configuration, ABI, payload hashes and dependencies alongside the artifact. Restrict every feed to one platform, role and ABI. The example uses the historical platform label for readability. Adopt the role and ABI allowlist below before serving role packages.

```text
feed/
    Packages
    Packages.gz
    expat_2.9.0-r7_qemuarm64.ipk
    expat-dev_2.9.0-r7_qemuarm64.ipk
    dbus_1.16.99-alpha-r2_qemuarm64.ipk
    dbus-dev_1.16.99-alpha-r2_qemuarm64.ipk
```

Treat this view as an immutable generation. Under a per-feed writer lock, merge completed source sets into the latest manifest, replacing the entire prior split of each changed producer. Verify checksums, add Filename, Size and SHA256sum to control stanzas, sort by package and version and generate both indexes from the same bytes. Validate field spelling with the pinned client. Rename the completed directory and atomically switch a current pointer. Pin the resolved generation for each reader until its transaction ends. Collect old snapshots only after pins expire. Reject a changed checksum under an existing identity. Repair a corrupted cache from verified artifacts or regenerate it.

**Local edit policy.** Keep a persistent locked release ledger per platform, role, ABI, source and upstream version. Hash source bytes including dirty changes, patches, options, tools, dependency content and split rules before assigning a revision. Reuse the current revision for identical inputs. For a changed input at the same upstream version allocate the next integer above every published release, even on a revert. Apply it to all siblings and regenerate exact dependencies. Record the mapping in the build lockfile for reproducible replay. Recover the high-water mark from publication records after cleanup or refuse to publish. Test r9 → r10 ordering with the actual solver. Never rely on overwriting equal-version archives. An upstream downgrade requires an explicit fresh root or reviewed version policy.

## Offline installation roots

```mermaid
flowchart TD
  F[One pinned feed] --> S[Host opkg with staging.conf]
  F --> T[Host opkg with target.conf]
  S --> A[Consumer sysroot and private database]
  T --> B[Profile root and independent database]
```

Generate one configuration per root with a local source such as `src/gz local file:///absolute/snapshot`, destination / and only approved architectures. Validate file URI handling and whether configuration paths are automatically prefixed. Require separate status, info, list cache, temp and lock locations, aiming for &lt;root&gt;/var/lib/opkg/{status,info,lists}. Trace real writes in a sandbox with host configuration read-only. Fail if a root touches another root or host state.

Prefer a fresh per-consumer staging root initially. Seed only the SDK base needed for compilation and install the declared binary closure. A shared mutable sysroot is cheaper but can mask missing dependencies. Later cache immutable roots by identical closure digest. Use a coherent sysroot for compiler and linker including startup objects. Set PKG_CONFIG_SYSROOT_DIR to that root, restrict PKG_CONFIG_LIBDIR to its target metadata directories and clear PKG_CONFIG_PATH. Check for double prefixes. Set CMAKE_SYSROOT and CMAKE_FIND_ROOT_PATH, restrict library, include and package search to the root and resolve programs on the host. Set Meson cross binaries and disable execution probes without an explicit emulator. Reject embedded build paths in .pc, CMake imports and RPATH.

Lock each writable root across update, solve, install and verification. For reproducible builds reconstruct from empty when selection changes. For development upgrades clone a consistent root, refresh lists, upgrade matching siblings together, verify removed files and compare with a fresh closure. Refuse removal with live reverse dependencies. Preserve edited conffiles and report pending merges. Discard failed clones. Block maintainer scripts and intercepts initially, isolate execution even on binfmt-enabled hosts and defer reviewed actions to idempotent first-boot services. Never run target binaries during installation.

## Role feeds and zlib splits

| Instance | Binary | Files under /usr | Dependency |
|---|---|---|---|
| zlib@primary | zlib | lib/libz.so.1 and versioned shared object | Role runtime ABI |
| zlib@primary | zlib-dev | include/zlib.h, include/zconf.h, lib/libz.so, lib/pkgconfig/zlib.pc | Exact same-release zlib |
| zlib@primary | zlib-staticdev | lib/libz.a | Exact same-release zlib-dev |
| zlib@mcu | zlib-dev | include/zlib.h, include/zconf.h, lib/libz.a | No separate runtime IPK |

Role-specific explicit file maps override split defaults. The MCU build provides a development archive while Linux firmware packaging uses a separate primary IPK for MCU data at /lib/firmware/sensor-fw.bin. Record that archive's imported MCU artifact hash and Linux file owner. See the [firmware recipe](ROLES-AND-INSTANCES.md#include-mcu-firmware-in-a-linux-rootfs).

```mermaid
flowchart LR
  L["zlib@primary"] --> P[Primary IPKs]
  M["zlib@mcu"] --> Q[MCU development IPK]
  P --> F[Pinned primary feed]
  Q --> G[Pinned MCU feed]
  F --> A[Native opkg primary transaction]
  G --> B[Native opkg MCU transaction]
  A --> S[Linux staging and database]
  A --> T[Linux runtime root and separate database]
  B --> U[MCU staging and database]
```

```text
bp/primary/<abi-primary>/feed/<generation>/
    Packages
    Packages.gz
    zlib_1.3.2-r1_bp-primary-<abi-token>.ipk
    zlib-dev_1.3.2-r1_bp-primary-<abi-token>.ipk
    zlib-staticdev_1.3.2-r1_bp-primary-<abi-token>.ipk
bp/mcu/<abi-mcu>/feed/<generation>/
    Packages
    Packages.gz
    zlib-dev_1.3.2-r1_bp-mcu-<abi-token>.ipk
```

Use a validated architecture token derived from platform, role and ABI. The names above are provisional. Validate token grammar and archive naming against pinned opkg. If using shortened tokens, check for collisions and verify the complete ABI in the manifest before transactions. Generate a per-root allowlist containing the role architecture and only approved portable data classes. Even an `all` package enters a root through a compatible, policy-approved feed and manifest. Refuse wrong-role or ABI archives before invoking opkg. Pin feed snapshots and forbid unrelated repositories, force flags and implicit architecture fallback.

These conceptual commands use separate configurations, feed snapshots and freshly allocated offline roots. The wrapper must lock and verify each transaction as described above.

```bash
"$HOST_DIR/bin/opkg" -f primary.conf -o "$PRIMARY_STAGING" update
"$HOST_DIR/bin/opkg" -f primary.conf -o "$PRIMARY_STAGING" install zlib-dev zlib-staticdev
"$HOST_DIR/bin/opkg" -f mcu.conf -o "$MCU_STAGING" update
"$HOST_DIR/bin/opkg" -f mcu.conf -o "$MCU_STAGING" install zlib-dev
```

Both roots resolve zlib-dev through their own feed and keep independent package databases. MCU staging requires native opkg only. A staging-only role rejects runtime installation before starting a transaction.

## First vertical slice

```mermaid
flowchart TD
  H[Native opkg] --> S[Install expat-dev in clean staging]
  A[Expat Autotools] --> B[Private install]
  B --> C[expat IPK]
  B --> D[expat-dev IPK]
  C --> F[Local index v1]
  D --> F
  F --> S
  S --> E[Headers plus matching runtime]
  E --> M[Cross-build D-Bus with Meson]
  M --> P[dbus and dbus-dev IPKs]
  P --> G[Local index v2]
  F --> G
  H --> T[Install dbus into empty target]
  G --> T
  T --> R[dbus plus expat runtime]
```

Request only expat-dev for the D-Bus build and only dbus for the target. Inspect both databases and the link command. Check the daemon's needed libraries and exclude headers, linker links and static archives from the target. Repeat unchanged, then edit Expat and verify revision and consumer changes using [Testing](TESTING.md).

## Profiles and images

```makefile
# minimal.mk
ROOTFS_PACKAGES += base-files busybox
ifeq ($(WITH_TARGET_OPKG),1)
ROOTFS_PACKAGES += opkg
endif

# development.mk (separate file)
include $(PROFILE_DIR)/minimal.mk
ROOTFS_PACKAGES += dbus coreutils strace gdbserver
```

Start with an empty target generation. Seed loader, libc and necessary compiler runtimes from a pinned base with a separate ownership manifest. Verify interpreter path and symbol versions, since opkg cannot enforce this external ABI. Later migrate these files as coordinated base packages before removing the allowlist. Install base-files and selected roots via the feed. Resolve BusyBox command collisions with an explicit alternatives policy. Apply platform overlays and device settings from a declared manifest, rejecting silent overwrites. Create device nodes from a reviewed table at image creation or use devtmpfs. Verify modes, numeric ownership, symlinks, service users and enablement. Defer unique machine IDs to first boot.

Export sorted installed names, versions, architectures, archive hashes and path owners together with base and overlay records. Exclude temporary lists and locks. Preserve a usable database for runtime opkg and omit host feed paths. Build ext4 or initramfs and boot artifacts from this frozen tree with controlled timestamps and IDs. Compare extracted manifests before promoting images.
