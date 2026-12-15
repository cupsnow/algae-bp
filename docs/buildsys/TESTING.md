# Proposed validation plan

Run `python3 buildsys/tests/test_config.py -v` from the repository root for the standalone Phase 1 configuration tests. See [configuration evidence](ROADMAP.md#first-review-evidence) and [toolchain evidence](ROADMAP.md#second-review-evidence). The remaining gates apply as features land. Use disposable workspaces, read-only sibling snapshots, an empty HOME, controlled PATH and no host package database writes. Save input locks, tool versions, normalized traces, exit status and before/after manifests with every result.

## Platform model regressions

Planned for the revised design. Use an empty environment with no site file unless testing precedence.

- Compare omitted APP_PLATFORM and explicit ub20. Require identical effective host selection, no SDK probes, no injected cross flags and no APP_BUILD in config. Keep unknown and empty platform errors.
- Select bp via site, override with ub20 on the command line and verify native mode. Test a native compiler override.
- Select bp and qemuarm64 explicitly for missing SDK tests. Check both can select the same SDK while keeping output paths separate.
- Use fake Linux and bare-metal compilers. Missing MCU tools must leave primary checks usable. Requesting MCU work must diagnose its missing compiler. Reject a Linux tuple for a bare-metal role and vice versa.
- Run both roles and a native helper in parallel. Inspect captured arguments for leaked compiler, sysroot or linker settings. Changing an MCU prefix must leave unrelated Linux and host fingerprints unchanged.

## Role and instance regressions

These are proposed gates. Use synthetic sources and fake compiler wrappers for framework coverage. Capture argv, environment, writable paths and stamp and manifest digests. Keep SDK and hardware checks in separate integration jobs so a missing MCU SDK leaves primary fixtures usable.

| Area | Required observations |
|---|---|
| Role registration | Implicit and explicit primary agree. Explicit auxiliary and several auxiliary roles register. Distinguish unknown role, known but unavailable platform role, and unsupported package role. Empty intersections leave unrelated builds usable |
| Instances and options | Register zlib@primary and zlib@mcu separately and together from one source. Verify independent configuration, paths, tool environments and stamps. Test additive flags, explicitly empty replacement, command-line/site/environment precedence and conflicting override diagnostics |
| Dependency lookup | Linux application resolves zlib-dev@primary. MCU firmware resolves zlib-dev@mcu. Remove the MCU producer and verify a qualified failure even with a valid primary build. Test duplicate and virtual providers, explicit artifact imports, missing exports and a cross-role cycle |
| IPKs and databases | Produce Linux runtime, development and static development IPKs plus MCU development IPK. Install into distinct offline roots, inspect headers and libraries, assert independent databases and reject a foreign architecture or full ABI mismatch. Trace child execution and require zero target binaries |
| Concurrent work | Build both zlib instances and a native helper under -j and in concurrent invocations. Check argv, sysroot and pkg-config isolation, no overlapping instance writable paths, jobserver tokens, feed publication and opkg locking |
| Incremental work | Rebuild primary and MCU individually. Change common source, one role compiler and one role configuration separately. Verify downstream consumers and cross-role artifact changes. Clean one instance and prove the other's outputs and published generations survive. Try symlink and ownership escapes |
| Firmware end to end | Build MCU zlib, stage zlib-dev, link sensor-fw, export and hash its firmware, publish the primary Linux IPK, install to a disposable Linux root and check checksum and ownership at /lib/firmware/sensor-fw.bin |

For real zlib validation inspect shared symlinks and static archive contents, then compile a Linux consumer against its standalone staging root. For MCU, inspect ELF attributes and undefined symbols with the pinned SDK, link against verified startup and linker inputs and record allocator and memory use. Exercise a streaming round trip on appropriate hardware or a verified simulator separately. See [the worked example](ROLES-AND-INSTANCES.md).

## Fast unit and fixture gates

| Exercise | Required observation |
|---|---|
| Remove compiler paths, run help, config, list then check for bp | first three succeed without probes or output directories, check fails naming compiler and platform |
| Set different site and command-line values, omit site, select unknown board | command line wins, defaults work, unknown selection reports valid names |
| Register two fixtures in reverse order | provider resolution independent of include order |
| Repeat a binary, introduce unknown name, ambiguous provider or A → B → A build edge | fail before recipes with owners or full cycle |
| Disable an optional dependency and plant its header only in legacy staging | build without feature or fail configure, never consume planted header |
| Compile a tiny library and consumer in clean roots | one producer invocation, configure waits for staged headers |
| Repeat with identical inputs and touch only a directory | no configure, compile, install or publication writes |
| Change a dirty source, patch order, configuration flag, SDK or dependency header separately | invalidate from the stage specified in [Architecture](ARCHITECTURE.md), unrelated producer stays intact |
| Inject compiler failure, interrupt private install, then retry | no success stamp for failure, fresh install contains no partial files |
| Compare -rebuild, -reconfigure and -clean | first restarts compile, second resets configure, third leaves siblings and published roots intact |
| Run two consumers under -j8 then in independent processes | no duplicate writers, lost index entries, leaked jobserver descriptors or mixed roots |

```bash
make -f Makefile.new help
make -f Makefile.new APP_PLATFORM=unknown check  # expect failure
make -f Makefile.new APP_PLATFORM=qemuarm64 check
make -f Makefile.new APP_PLATFORM=qemuarm64 -j8 dbus expat
make -f Makefile.new APP_PLATFORM=qemuarm64 V=1 dbus
make -f Makefile.new APP_PLATFORM=qemuarm64 expat-reconfigure
```

## Archive and offline fixtures

Build a synthetic DESTDIR containing headers, .pc and CMake metadata, a SONAME chain, a real plugin, static library, debug file, hardlinks, executable, manual and edited conffile. Test /usr/lib64 and a multiarch directory. Inspect a single selected archive at a time.

```bash
ar t "$IPK"
ar p "$IPK" control.tar.gz | tar -tzf -
ar p "$IPK" control.tar.gz | tar -xzOf - ./control
ar p "$IPK" data.tar.gz | tar --numeric-owner -tvzf -
sha256sum "$IPK"
```

Check member order, version, architecture, exact dependencies, conffiles, link targets, owner and mode against golden manifests. Rebuild with changed workspace path and umask under the same release lock and compare bytes. Add duplicate ownership, unmatched payloads and escaping links individually. Each must fail before publication.

Run the [native probe and offline commands](IPK-DESIGN.md) with a read-only host filesystem outside fixture paths. Trace filesystem writes and child processes. Reject any target execution or shared state. Remove a required IPK, substitute an incompatible architecture, corrupt a checksum and create a file conflict in separate snapshots. Each transaction must fail without promoting a root. Race two updates and two installs, verify snapshot consistency and independent status and list files. Test r9 to r10 at fixed upstream version, changed conffile preservation, removed path cleanup, reverse dependency refusal and subsequent clean removal. Compare with a clean reconstruction accounting for intentional local edits.

## qemuarm64 acceptance record

Use a new ABI generation. Set APP_PLATFORM=qemuarm64 on every project command. Capture each result separately.

- [ ] Build native host opkg.
- [ ] Build Expat.
- [ ] Generate expat.ipk.
- [ ] Generate expat-dev.ipk.
- [ ] Generate the local package feed.
- [ ] Install expat-dev into staging using opkg.
- [ ] Confirm Expat runtime is installed automatically.
- [ ] Cross-compile D-Bus against the new staging sysroot.
- [ ] Generate dbus.ipk.
- [ ] Install dbus into a clean target root.
- [ ] Confirm Expat runtime is installed automatically.
- [ ] Confirm no unintended development files exist in the target.
- [ ] Verify incremental rebuild behavior.
- [ ] Verify the original Makefile remains operational.

Use expat@primary-ipk before expat@primary-install-staging, then dbus@primary-ipk and dbus@primary-install-target. Assert exact versions in status and inspect the daemon with cross readelf -d. Verify the Meson log locates Expat only inside the declared root. Compare target paths to the runtime allowlist, including absence of .pc, headers, .a and linker-only symlinks. Repeat, edit the source fixture without changing upstream version, verify a newer release, updated consumer staging and no unrelated rebuild. The [artifact diagram](IPK-DESIGN.md) defines expected ordering.

## Regression and CI proposal

* On every change run registry, cleanup guard and splitter tests unprivileged. Use a sentinel outside the output and test symlink and empty path rejection. Run native bootstrap and offline fixtures on a pinned Linux runner.
* On provisioned runners compare a separate unchanged legacy checkout with v2 using identical source pins. Review recipes before running legacy help and package builds. Never use distclean or recursive dry runs for discovery. Compare sorted files, hashes, modes, owners, symlinks, ELF dependencies and config, recording intentional prefix differences.
* Nightly run qemuarm64 clean and incremental profiles. Boot a disposable image, capture serial output through init, verify mounted root, console and D-Bus service, then shut down. Time out on panic or missing service. Verify bp has a separate feed despite the common CPU. Exercise ub20 native workflows and supported bbb/xm ARM or site air192 configurations only where SDKs exist. Mark unavailable jobs skipped.
* Before cutover require a supervised BeaglePlay boot from approved spare media. Check DT identity, module ABI, firmware loading, networking and reboot with recovery media available. Keep flashing outside CI. Archive comparison reports and block promotion on unexplained differences.
