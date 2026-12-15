# Side-by-side migration

```mermaid
flowchart LR
  A[Legacy Makefile] --> B[Reference artifacts]
  C[Makefile.new] --> D[Isolated artifacts]
  B --> E[Compare manifests and boot]
  D --> E
  E -->|approved| F[Change default]
  E -->|regression| A
  F --> G[Legacy rollback window]
```

Keep both builders usable from one source layout, with independent outputs. Never invoke legacy installs to satisfy a migrated source. Use an audited old archive only as a comparison fixture. Preserve the existing Makefile until the final gate.

| Existing command after make | Proposed after make -f Makefile.new | Difference |
|---|---|---|
| APP_PLATFORM=bp expat | APP_PLATFORM=bp expat-build | compile only, bare expat also packages |
| expat_defconfig | expat-reconfigure | refresh configuration and downstream outputs |
| expat_install | expat-install-staging | temporary expat_install alias reports selected root and includes development closure |
| expat_destpkg or expat_ipk | expat-ipk | complete indexed split |
| dbus_destdep_install | dbus-install-target | explicit runtime closure, use -install-staging for build dependencies |
| ipk | expat-ipk dbus-ipk | independent producer goals |
| depgraph | depgraph | typed edges instead of a preset list |
| APP_PLATFORM=bp dist | APP_PLATFORM=bp dist | gated profile and image |
| distclean | individual -clean goals | no alias for shared deletion |

**Default change planned.** The legacy builder and current Phase 1 prototype default to bp. In the revised design, commands without a platform default to native ub20 when no site or environment selection exists. For every board command above, carry the intended APP_PLATFORM on both sides, including rows showing only goal names. Audit CI, wrappers and recursive calls before changing defaults.

Remove APP_BUILD from v2 site files and scripts. Replace architecture-based output paths with platform and role paths. Move compiler settings into [named toolchains](ARCHITECTURE.md#named-toolchains-and-flat-roles). Keep the old Makefile unchanged.

Accept APP_PLATFORM, APP_ATTR feature tokens, primary cross CROSS_COMPILE and V. Map PKGDIR2 to SOURCE_DIR (parent by default) and reviewed package_DIR overrides to S_SOURCE_DIR. Honor trusted site.mk paths after validation. Warn on unknown feature tokens and reject inconsistent compiler tuples. Replace BUILD_SYSROOT with a generated consumer STAGING_DIR and refuse legacy DESTDIR injection. Implement aliases as phony prerequisites and warn when semantics differ. Do not silently redirect scripts that expect tar archives.

## Port packages to roles

- Omit ROLES for ordinary primary-only packages, such as Expat. Existing unqualified v2 package and lifecycle aliases select primary.
- Replace the historical singular package toolchain selector with `<PKG>_ROLES := mcu` for an auxiliary-only package. Request the explicit role and obtain its toolchain from the platform. Express Linux consumption of its firmware through an artifact edge.
- Keep one definition for libraries such as zlib. Add role-specific classes, options and binary splits. Translate zlib's legacy out-of-tree configure, CROSS_PREFIX and empty prefix to isolated Linux configure and private /usr install. Keep pkg-config in the Linux development IPK. Validate the generic MCU archive separately using [the zlib recipe](ROLES-AND-INSTANCES.md#register-zlib-once).
- Review recursive product substitutions such as the U-Boot `bp-r5`, `bp-a53` and `bp-a53-emmc` builds. Express processor differences as roles after verifying SDK and ABI, and keep boot media or image variants in product configuration. Preserve distinct writable trees for differing configurations and connect boot stages through manifest-pinned artifact edges. Move native helper recursion such as genimage under the host context.
- Measure old and new outputs separately. Keep legacy archive consumers on legacy commands until a corresponding migration gate passes.

## Port procedure

1. Capture legacy source revision, patches, options, dependency archive manifests, install prefix and enabled platform features in an isolated workspace. Record which paths come from the base.
2. Classify each dependency as native, build binary, runtime or artifact. Port prerequisites first. Translate special configuration into small hooks. Convert empty-prefix layouts to /usr deliberately and audit loader, service and pkg-config paths.
3. Register one source, build in a fresh generation and inspect every split. Test from a minimal staging root with no legacy path access. Compare installed bytes, SONAME, permissions and configuration with the reference. Explain expected differences in the review.
4. Run a repeat, local edit, upgrade and failed install. Attach evidence by platform, update the row below and add the profile entry only after acceptance. Roll back by reverting that isolated registration/profile change and selecting the previous feed and image together. Keep external sources intact.

## Candidate inventory

Rows derive from literal _BUILDDIR declarations and DEF_DESTDEP or SIMPLE_APP2 registrations in Makefile and the included ncursesw and libdrm2 fragments. This is a migration queue, including helpers and board projects. Class is a proposal. Generic means inspect the custom recipe before choosing a narrower class. Dependencies are literal source-level _DEP hints before site and feature overrides. A dash means audit required, never proof of independence. In particular check zlib for libarchive. See [baseline](EXISTING-BUILDER.md).

| Package or component | Proposed class | Legacy dependency hints | Migration | Validation |
|---|---|---|---|---|
| atf | make | — | pending | untested |
| optee | make | — | pending | untested |
| uboot | kconfig | — | pending | untested |
| linux | kconfig | — | pending | untested |
| busybox | kconfig | — | pending | untested |
| dtwko | generic | — | pending | untested |
| aic8800d80 | generic | — | pending | untested |
| cjson | cmake | — | pending | untested |
| jsonc | generic | — | pending | untested |
| attr | autotools | — | pending | untested |
| libcap | make | — | pending | untested |
| acl | autotools | attr | pending | untested |
| libxcrypt | generic | — | pending | untested |
| coreutils | autotools | libcap | pending | untested |
| e2fsprogs | autotools | utilinux | pending | untested |
| mmcutils | make | — | pending | untested |
| libgpiod | generic | — | pending | untested |
| zlib | make (primary), generic (MCU draft) | — | pending | untested |
| lzo | generic | — | pending | untested |
| tar | generic | — | pending | untested |
| mtdutils | generic | zlib acl lzo e2fsprogs openssl | pending | untested |
| popt | generic | — | pending | untested |
| libaio | generic | — | pending | untested |
| lvm2 | generic | libaio | pending | untested |
| cryptsetup | generic | popt lvm2 jsonc openssl utilinux | pending | untested |
| qemu | generic | mtdutils glib | pending | untested |
| swupdate | generic | — | pending | untested |
| procps | generic | — | pending | untested |
| readline | autotools | ncursesw | pending | untested |
| locale | generic | — | pending | untested |
| sqlite3 | generic | — | pending | untested |
| libiconv | generic | — | pending | untested |
| gettext | generic | — | pending | untested |
| iconvgettext | generic | — | pending | untested |
| oniguruma | generic | — | pending | untested |
| pcre2 | generic | — | pending | untested |
| libffi | autotools | — | pending | untested |
| libasound | generic | — | pending | untested |
| screen | generic | ncursesw terminfo libxcrypt acl | pending | untested |
| libevent | generic | — | pending | untested |
| tmux | autotools | ncursesw libevent locale terminfo | pending | untested |
| bashcomp | generic | — | pending | untested |
| bash | autotools | — | pending | untested |
| libxml2 | generic | — | pending | untested |
| expat | autotools | — | pending | untested |
| libarchive | cmake | — | pending | untested |
| libsolv | cmake | zlib | pending | untested |
| opkg | cmake | libarchive libsolv | pending | untested |
| dbus | meson | expat | pending | untested |
| openssl | generic | zlib | pending | untested |
| libnl | autotools | — | pending | untested |
| x264 | generic | — | pending | untested |
| live555 | generic | openssl | pending | untested |
| onvifsrvd | generic | — | pending | untested |
| wl18xx | generic | libnl | pending | untested |
| rfkill | generic | — | pending | untested |
| wt | generic | — | pending | untested |
| trivy | generic | — | pending | untested |
| beszel | generic | — | pending | untested |
| iw | make | libnl | pending | untested |
| openssh | autotools | zlib openssl | pending | untested |
| utilinux | generic | ncursesw | pending | untested |
| elfutils | generic | — | pending | untested |
| glib | meson | pcre2 utilinux libffi iconvgettext | pending | untested |
| kmod | generic | — | pending | untested |
| v4lutils | generic | jsonc | pending | untested |
| systemd | meson | libcap utilinux | pending | untested |
| mosquitto | generic | openssl cjson | pending | untested |
| wpasup | make | openssl libnl | pending | untested |
| hostapd | make | openssl libnl | pending | untested |
| libical | cmake | — | pending | untested |
| bluez | autotools | utilinux dbus glib libical readline systemd libasound | pending | untested |
| cpython | autotools | openssl readline zlib utilinux | pending | untested |
| kmscube | meson | libdrm | pending | untested |
| cc1352flash | generic | — | pending | untested |
| zephyr_test2 | generic | — | pending | untested |
| ccblinky | generic | — | pending | untested |
| mcumgr | generic | — | pending | untested |
| nano33smp | generic | — | pending | untested |
| nano33test2 | generic | — | pending | untested |
| nano33ncs2 | generic | — | pending | untested |
| esp32hci | generic | — | pending | untested |
| esp32usbr | generic | — | pending | untested |
| ccrcp | generic | — | pending | untested |
| lighttpd | generic | — | pending | untested |
| fcgi2 | generic | — | pending | untested |
| jimtcl | generic | — | pending | untested |
| openocd | generic | jimtcl | pending | untested |
| admin2 | generic | cjson | pending | untested |
| libconfuse | generic | — | pending | untested |
| genimage | generic | libconfuse | pending | untested |
| br2 | generic | — | pending | untested |
| dummy1 | generic | — | pending | untested |
| tester1 | generic | zlib libnl x264 live555 wpasup libgpiod | pending | untested |
| cltest2 | generic | — | pending | untested |
| libdrm | meson | — | pending | untested |
| ncursesw | autotools | — | pending | untested |
| terminfo | generic | — | pending | untested |

## Ordering and transition

After the Expat and D-Bus gate, prove multi-role zlib, then port the remaining foundational libraries and compression packages (attr before acl, zlib before OpenSSL and libsolv). Bring up ncursesw before utilinux, then e2fsprogs and mtdutils. Port system utilities and networking after their prerequisites, including libnl before iw. Move graphics and multimedia after libdrm and codec dependencies, then applications such as tester1. Check extra recipes such as curl, socat and iperf separately. Treat MCU projects and external build integrations as explicit scope reviews. Keep BSP and board images last.

Require clean QEMU and hardware reports plus a compatibility log for site overrides and CI before switching the default. Tag the last known-good legacy revision and retain a tested legacy entry and images for rollback. Document the rollback owner and support period at cutover. Remove old rules in a separate reviewed change after the window closes.
