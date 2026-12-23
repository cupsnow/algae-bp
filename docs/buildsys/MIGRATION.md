# Migration reference

Keep the production Makefile available during planning. Use the inventory below as leads for source inspection. Recheck each recipe against the selected platform, attributes and site settings before porting it.

For each workflow, record its current invocation, source and work paths, dependencies and delivered files. Compare the proposed upstream delegation with direct upstream behavior and compare managed outputs with a legacy build using an explicit platform. Audit scripts that rely on implicit board selection. Verify image boot and rehearse rollback before changing production entry points.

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
| zlib | generic | — | pending | untested |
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
