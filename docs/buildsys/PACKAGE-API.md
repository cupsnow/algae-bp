# Proposed package definition contract

All snippets are design examples. Validate upstream options and supply release metadata from pinned checkouts before use. One file under buildsys/packages/&lt;name&gt;/ registers one source. Use lowercase ASCII names starting with a letter and continuing with letters, digits or hyphens. Convert to uppercase and map hyphens to underscores for variable keys. Reserve generated target suffixes. Reject normalized collisions, duplicate owners, undefined classes, malformed metadata and unknown enabled dependencies with file, field and producer diagnostics.

Use the same class for host products and board packages. Apply cross arguments only when the selected role declares a cross toolchain. For example, `SENSOR_FW_TOOLCHAIN_ROLE := mcu` selects the platform’s MCU settings for that source alone. Native build helpers in S_HOST_DEPENDS always use host tools. See [platform selection](ARCHITECTURE.md#platform-and-toolchain-selection).

## Variables

S denotes the source key and B a binary key. The main binary normally shares the source name. Lists use whitespace separated atoms. Keep paths without whitespace initially and pass structured strings through metadata files, never shell eval.

| Field | Meaning and proposed default |
|---|---|
| register-package argument, S_NAME | canonical source name, optional NAME must agree |
| S_SOURCE_DIR, S_VERSION, S_RELEASE | absolute read-only input, required upstream version, positive revision starting at 1 subject to the local ledger |
| S_CLASS, S_PATCHES | required backend, ordered patch paths relative to definition |
| S_TOOLCHAIN_ROLE | proposed selector, defaults to primary (implicit native on ub20). Firmware may select mcu when declared by the platform |
| S_BUILD_DEPENDS, S_HOST_DEPENDS | staged binary names and native tool names, both empty by default |
| S_CONFIGURE_ARGS, S_CPPFLAGS, S_CFLAGS, S_CXXFLAGS, S_LDFLAGS | append to platform defaults without removing sysroot guards |
| S_MAKE_ARGS, S_INSTALL_ARGS | backend arguments, cannot redirect DESTDIR outside private root |
| S_PACKAGES | emitted binary names, defaults to source name |
| B_FILES, S_EXCLUDE_FILES | explicit relative globs before defaults, audited removals with rationale |
| B_DEPENDS, B_PROVIDES, B_CONFLICTS | binary requirements, capability aliases and incompatible packages |
| B_CONFFILES | absolute target paths owned by B |
| B_DESCRIPTION, B_LICENSE, B_ARCH | inherit source description and SPDX expression, default platform architecture, allow all for checked portable data |
| S_PRE_&lt;STAGE&gt;_HOOKS, S_POST_&lt;STAGE&gt;_HOOKS | ordered names of recipe macros, default empty |
| S_&lt;STAGE&gt;_CMDS | replace one class method, retain hooks and stamp validation |

Normalize lifecycle names to uppercase underscores, e.g. INSTALL_PRIVATE_DESTDIR. Run pre hooks, method and post hooks in order with source key as call argument. Supply absolute SRC_DIR (snapshot), BUILD_DIR, DESTDIR, STAGING_DIR and HOST_DIR in recipe context. Hooks must be repeatable and confined to owned paths. Custom packaging still passes common ownership and manifest checks. A bare same-source dependency means exact full version by default. For external constraints propose a separate B_DEPENDS_VERSION_&lt;KEY&gt; such as `>= 2.6-r1`. Validate against the chosen opkg parser.

## Class defaults

| Class | Configure | Compile and install |
|---|---|---|
| generic | no configure | explicit methods for nontrivial work, require private payload |
| make | prepare writable copy | recursive Make with cross variables, install with DESTDIR |
| autotools | autoreconf in snapshot if needed, configure with build/host tuples and /usr prefix | out-of-tree Make then staged install |
| cmake | -S/-B with generated toolchain and /usr prefix | cmake --build then DESTDIR environment for cmake --install |
| meson | meson setup with cross file and /usr prefix | meson compile and meson install with private destdir |
| kconfig | seed defconfig and reconcile olddefconfig where supported | explicit ARCH, CROSS_COMPILE and O=, package-specific install |

Keep boot firmware layouts, kernel module installation and image partitioning explicit. Never apply a generic userspace install to boot artifacts.

## Proposed integration definitions

```makefile
EXPAT_CLASS := autotools
EXPAT_SOURCE_DIR := $(SOURCE_DIR)/libexpat/expat
EXPAT_VERSION := $(PINNED_EXPAT_VERSION)
EXPAT_RELEASE := 1
EXPAT_DESCRIPTION := XML parser
EXPAT_LICENSE := MIT
EXPAT_CONFIGURE_ARGS := --disable-openssl --enable-static
EXPAT_PACKAGES := expat expat-dev expat-staticdev
EXPAT_FILES := usr/lib/libexpat.so.*
EXPAT_DEV_FILES := usr/include/expat*.h usr/lib/libexpat.so usr/lib/pkgconfig/expat.pc
EXPAT_STATICDEV_FILES := usr/lib/libexpat.a
EXPAT_DEV_DEPENDS := expat
EXPAT_STATICDEV_DEPENDS := expat-dev
$(eval $(call register-package,expat))

DBUS_CLASS := meson
DBUS_SOURCE_DIR := $(SOURCE_DIR)/dbus
DBUS_VERSION := $(PINNED_DBUS_VERSION)
DBUS_DESCRIPTION := Message bus
DBUS_LICENSE := $(PINNED_DBUS_LICENSE)
DBUS_BUILD_DEPENDS := expat-dev
DBUS_DEPENDS := expat
DBUS_PACKAGES := dbus dbus-dev
DBUS_DEV_FILES := usr/lib/dbus-1.0/include/**
DBUS_DEV_DEPENDS := dbus
$(eval $(call register-package,dbus))
```

The repository uses Meson for D-Bus. An Autotools variant would require an upstream revision supporting it. Check libdir, validate licenses and audit extra outputs such as xmlwf, .la and man pages. Declare additional packages or disable those features before accepting the split.

## Smaller fixtures

These fragments assume fixture version, description and license fields supplied by the test harness.

```makefile
BANNER_CLASS := generic
BANNER_SOURCE_DIR := $(SOURCE_DIR)/banner
BANNER_CONFFILES := /etc/issue
define BANNER_INSTALL_PRIVATE_DESTDIR_CMDS
	install -Dm644 "$(SRC_DIR)/issue" "$(DESTDIR)/etc/issue"
endef
define check_banner
	test -s "$(DESTDIR)/etc/issue"
endef
BANNER_POST_INSTALL_PRIVATE_DESTDIR_HOOKS := check_banner
$(eval $(call register-package,banner))

HELLO_CLASS := make
HELLO_SOURCE_DIR := $(SOURCE_DIR)/hello
HELLO_MAKE_ARGS := PREFIX=/usr
$(eval $(call register-package,hello))

VIEWER_CLASS := cmake
VIEWER_SOURCE_DIR := $(SOURCE_DIR)/viewer
VIEWER_HOST_DEPENDS := codegen
VIEWER_CONFIGURE_ARGS := -DBUILD_TESTING=OFF
$(eval $(call register-package,viewer))
```

## Rule generation and interface

Use include and foreach to register metadata first, then call a small emitter for each validated source. This abbreviated example illustrates expansion only. The real rule also needs fingerprints, locking and output verification.

```makefile
define emit-build
.PHONY: $(1)-build
$(1)-build: $(OUT)/build/$(1)/.stamp_built
$(OUT)/build/$(1)/.stamp_built: private PKG := $(1)
$(OUT)/build/$(1)/.stamp_built: $(OUT)/build/$(1)/.stamp_configured | $(OUT)/logs
	$$(call compile-and-validate,$$(PKG))
	touch $$@.tmp && mv $$@.tmp $$@
endef
$(foreach p,$(SOURCES),$(eval $(call emit-build,$(p))))
```

eval expands its argument before parsing. Expand $(1) immediately and defer automatic variables and recipe calls with doubled dollars. Prefer inspectable emitted prerequisites to nested eval or shell-generated Make syntax.

| Generated suffix or command | Contract |
|---|---|
| -prepare, -configure, -build | stop after named stage including prerequisites |
| bare source, -ipk | publish complete binary set |
| -install-staging, -install-target | request development closure where declared, or main runtime closure respectively |
| -clean, -rebuild, -reconfigure | remove owned scratch, restart compile, or restart configure and downstream work |
| -info, -depends, -rdepends | show effective metadata, forward or reverse edges with type and provider |
| help, config, list, depgraph | read-only discovery without SDK |
| check | probe selected platform and report all missing requirements |
| feed-index, staging-list, target-list | rebuild validated index or report selected installed databases with root identity |
| rootfs, dist | reconcile profile, then assemble platform images for dist |

See [command examples](README.md) and [compatibility aliases](MIGRATION.md).
