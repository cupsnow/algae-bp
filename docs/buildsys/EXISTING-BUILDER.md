# Static audit of cupsnow/algae-bp

Baseline `main` at `5f6f9608b4ce695ccbfa12390bbfb6b2ba158cdd`. Line numbers refer to that snapshot. No tracked AGENTS.md or GitHub Actions workflows were found. No Make recipes were run. Recursive $(MAKE) lines can execute even under dry run.

## Follow a request through the current tree

* Makefile (4,742 newline characters), lines 3–41, includes builder/proj.mk then optional site.mk, exports Bash, checks MAKELEVEL at 20 and selects help. Help accumulates prerequisites at 147, 154 and 230. PARALLEL_BUILD normally expands to -j20. Nested builds can oversubscribe. Compare explicit .PHONY at 2129 with help and expat_install, which risk collisions with files.
* builder/proj.mk sets PROJDIR from the working directory, BUILDDIR to ./build and DESTDIR to ./destdir. It derives CC, AR and READELF from CROSS_COMPILE. PKGDIR points inside package/, PKGDIR2 to the parent and BUILDDIR2 to ../build. Most source checkouts are siblings. The checkout alone cannot reproduce the build.
* APP_PLATFORM defaults to bp. APP_ATTR combines its platform list (bp wl18xx powervr gdbserver for bp) with coreutils. Both bp and qemuarm64 select APP_BUILD=aarch64, bbb and xm select arm, ub20 falls through to its own name. builder/site-qemuarm64.mk also illustrates local air192 overrides and GLib flags spanning two roots. It is an example, not an automatic include.
* Lines 44–105 search tool/gcc-aarch64 and tool/gcc-arm, derive prefixes with -dumpmachine and query -print-sysroot for TOOLCHAIN_SYSROOT. The path guards at 76 and 81 run while parsing, so even help can fail before a recipe. BUILD_SYSROOT normally resolves to ../build/sysroot-&lt;platform&gt;. BUILD_STAGINGROOT and site paths extend include and library searches. This makes undeclared dependencies difficult to detect.
* .gitignore covers /build/, /destdir/, /site.mk and /.venv/, leaving build-v2 for a future ignore change. requirements.txt includes Meson, Ninja and Python tooling. It does not pin an opkg checkout.

## Package mechanics

At 2080 onward expat uses ../libexpat/expat, runs autoreconf there if configure is absent, configures out of tree with an empty prefix and installs via recursive Make. BUILD_PKGCFG_USAGE can remove metadata. At 2254 dbus_DEP adds expat, but dbus_defconfig actually uses Meson, a generated cross file, / prefix and libdir lib. A dependency declared for archive extraction does not guarantee it precedes a direct configure request.

builder/proj.mk:114–134 generates three related paths with DEF_DESTDEP. For expat_destpkg a temporary sibling install becomes ../build/expat-&lt;platform&gt;-destpkg.tar.xz. expat_destpkg_install extracts it with one component stripped. The recursive _destdep_install path first schedules the corresponding dependency installs. An existing archive is an order-only prerequisite here. Source edits need explicit refresh. Extraction does not record owners or delete obsolete files.

builder/ncursesw.mk (included at 1378) specializes configure and terminfo for bp and ub20. builder/libdrm2.mk (3187) substitutes sysroot and compiler into a Meson template and activates a Python environment. Both key working paths by APP_BUILD, so distinct platforms can share state. SIMPLE_APP1 and SIMPLE_APP2 at 4231–4263 show reusable application rules. Preserve these concise call sites while replacing duplicated configure/install conventions. See the [migration inventory](MIGRATION.md).

## Runtime trial and solver evidence

Makefile:2125–2137 chains ipk → dbus_ipk → expat_ipk. D-Bus requests its archive recursively. IPK_DIR defaults to build/ipk-&lt;platform&gt;, IPK_ARCH to APP_PLATFORM and IPK_RELEASE to 1.

builder/build-ipk.py accepts only the two trusted archives. It extracts with the data filter, expects one top directory and reads Version from lib/pkgconfig/{expat,dbus-1}.pc. It deletes .a and .la files and selected include, metadata, documentation and D-Bus directories in the temporary copy. This negative filter can leave linker .so symlinks. It sets Depends on expat for dbus and records etc files plus system.conf and session.conf as conffiles. It writes debian-binary 2.0 and two gzip tar members with host ar after unlinking the previous output. Reuse the envelope and metadata fixtures. Replace deletion with ownership classification, validate versions, normalize timestamps and publish atomically. There is no development feed or offline staging step here.

| Evidence | Interpretation |
|---|---|
| docs/ipk.md, Build and stage opkg | Historical internal solver, static archive support, wget and pre-staged zlib. The documented trial does not establish today's linkage. |
| Makefile:2139–2171 | libarchive enables zlib and disables shared builds and several codecs. Its prerequisite uses libarchive_CROSSFILE while the command uses opkg_CROSSFILE. No matching explicit libarchive_DEP on zlib is evident. |
| 2175–2211 | libsolv_DEP adds zlib and CMake gets explicit include and lib/libz.so paths. |
| 2215–2250 | opkg_DEP adds libarchive and libsolv. Static libopkg is requested, curl, GPGME and XZ disabled. Processor uses the bp variable. opkg_install writes architecture and intercept settings. No explicit solver selection here proves the resulting backend. |

The sibling projects and a host opkg executable were absent during the original audit. The Phase 1 checkout has a sibling opkg tree at `6a3ce19` and a preexisting `tool/bin/opkg`. Native closure, executable version, offline flags and actual solver remain unverified. [Bootstrap experiments](IPK-DESIGN.md) must precede integration.

## Images and high-risk boundaries

Makefile:4263–4356 defines ext4 and FAT helpers. dist_rootfs_phase1 installs BusyBox before standalone commands. Phase 2 copies toolchain and prebuilt/common and platform files with overwrite risk. dist dispatches to dist-qemuarm64 (4371–4449, including initramfs work) or dist-bp (4450–4657, DTB, overlays, SD/eMMC boot files and genimage). Compare linux-qemuarm64.config, ubootenv-qemuarm64.txt, linux-bp.config, builder/genimage_bp.cfg and builder/run_qemu.sh with docs/qemuarm64-devlog.md. Keep device operations in builder/dd_rootfs.sh and builder/sd2.py outside automated tests.

memo_git uses atfa_DIR at 4683 although atf_DIR is defined at 276. distclean at 4695 removes even the shared ../build by default. Never use it to reset migration fixtures.

## Phase 1 branch audit

At `dfeb35e1` Makefile.new includes the standalone core configuration, platform, toolchain, checks and help files. The prototype defaults to bp, derives APP_BUILD, and has no package registry. The existing tests exercise that prototype. The roles interface is documented in [Roles and instances](ROLES-AND-INSTANCES.md).

Legacy zlib builds out of tree at `../build/zlib-$(APP_BUILD)`. Its configure command supplies CROSS_PREFIX and platform-specific CFLAGS and configure arguments, but an existing configure.log is an order-only prerequisite of build and install. Because bp and qemuarm64 both derive aarch64, they can reuse that writable directory and its configuration. zlib_install writes to BUILD_SYSROOT and may remove pkg-config metadata. DEF_DESTDEP provides archive-based installation with a platform archive name. Overriding zlib_BUILDDIR can separate a particular invocation, while dependency and freshness tracking remain keyed by legacy goals.

Legacy U-Boot already needs several configurations in one board build. It recursively substitutes bp-r5, bp-a53 and bp-a53-emmc as APP_PLATFORM values. Some native helpers similarly recurse with ub20, for example genimage. These are useful migration inputs for product roles and native host tools.

The inspected sibling zlib 1.3.2 has configure, Makefile.in and CMake support. Inspecting the static and shared targets established the source lists and install layout used in the proposed example. It did not establish that any MCU SDK can compile, link or execute the proposed firmware. See [zlib integration gates](TESTING.md#role-and-instance-regressions).
