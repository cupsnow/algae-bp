# Proposed package definition contract

All snippets are design examples. Validate upstream options and supply release metadata from pinned checkouts before use. One file under buildsys/packages/&lt;name&gt;/ registers one source. Use lowercase ASCII names starting with a letter and continuing with letters, digits or hyphens. Convert to uppercase and map hyphens to underscores for variable keys. Reserve generated target suffixes. Reject normalized collisions, duplicate owners, undefined classes, malformed metadata and unknown enabled dependencies with file, field and producer diagnostics.

Register each source once. `<PKG>_ROLES` declares supported roles and defaults to `primary` only when undefined. An explicitly empty role list is invalid. Available instances are the intersection with `PLATFORM_ROLES`. Registration itself schedules nothing. For example, declare `SENSOR_FW_ROLES := mcu` for an auxiliary-only source. See the [complete zlib recipe](ROLES-AND-INSTANCES.md#register-zlib-once).

## Variables

S denotes the source key and B a binary key. The main binary normally shares the source name. Lists use whitespace separated atoms. Keep paths without whitespace initially and pass structured strings through metadata files, never shell eval.

| Field | Meaning and proposed default |
|---|---|
| register-package argument, S_NAME | canonical source name, optional NAME must agree |
| S_SOURCE_DIR, S_VERSION, S_RELEASE | absolute read-only input, required upstream version, positive revision starting at 1 subject to the local ledger |
| S_CLASS, S_PATCHES | required backend, ordered patch paths relative to definition |
| S_ROLES | supported role names, defaults to primary |
| S_BUILD_DEPENDS, S_HOST_DEPENDS | staged binary names and native tool names, both empty by default |
| S_CONF_OPTS, S_CPPFLAGS, S_CFLAGS, S_CXXFLAGS, S_LDFLAGS | append to platform defaults without removing sysroot guards |
| S_MAKE_ARGS, S_INSTALL_ARGS | backend arguments, cannot redirect DESTDIR outside private root |
| S_PACKAGES | emitted binary names, defaults to source name. Explicit empty list supports artifact-only instances |
| S_STAGING_PACKAGES | binary roots for explicit staging, defaults to emitted -dev and -staticdev outputs, or the main binary if there are no development outputs |
| S_ARTIFACTS, S_ARTIFACT_DEPENDS | named exports in BUILD_DIR and explicit imports, empty by default |
| B_FILES, S_EXCLUDE_FILES | explicit relative globs before defaults, audited removals with rationale |
| B_DEPENDS, B_PROVIDES, B_CONFLICTS | binary requirements, capability aliases and incompatible packages |
| B_CONFFILES | absolute target paths owned by B |
| B_DESCRIPTION, B_LICENSE, B_ARCH | inherit source description and SPDX expression, default role and ABI architecture, allow all for checked portable data |
| S_PRE_&lt;STAGE&gt;_HOOKS, S_POST_&lt;STAGE&gt;_HOOKS | ordered names of recipe macros, default empty |
| S_&lt;STAGE&gt;_CMDS | replace one class method, retain hooks and stamp validation |

Normalize lifecycle names to uppercase underscores, e.g. INSTALL_PRIVATE_DESTDIR. Run pre hooks, method and post hooks in order with source key as call argument. Supply absolute SRC_DIR (snapshot), BUILD_DIR, DESTDIR, STAGING_DIR HOST_DIR, TARGET_TUPLE, tools, flags and resolved CONF_OPTS in recipe context. Hooks must be repeatable and confined to owned paths. Custom packaging still passes common ownership and manifest checks. A bare same-source dependency means exact full version by default. For external constraints propose a separate B_DEPENDS_VERSION_&lt;KEY&gt; such as `>= 2.6-r1`. Validate against the chosen opkg parser.

## Variable resolution

Use `<KEY>_<FIELD>_<role>` for either source or binary fields. For example, ZLIB_DEV_FILES_mcu describes paths owned by the binary zlib-dev in the MCU role. Restrict role suffixes to declared vocabulary during schema validation and reject suffixes that would collide with another field. Resolve origin precedence as defined in [Architecture](ARCHITECTURE.md#configuration-precedence) before composing the selected fields. Toolchain and role flags are separate from the package flag pair.

| Policy | Fields |
|---|---|
| Replace if role field is defined, including explicit empty | CLASS, SOURCE_DIR, VERSION, RELEASE, PACKAGES, STAGING_PACKAGES, file maps, scalar metadata and custom stage commands |
| Append common then role, preserving order | CPPFLAGS, CFLAGS, CXXFLAGS, LDFLAGS, CONF_OPTS, MAKE_ARGS, INSTALL_ARGS, patch lists, dependencies, artifacts and pre/post hooks |

To replace an additive value, use a role-specific `<KEY>_<FIELD>_<role>_MODE := replace` with a defined role value. An empty value with this mode clears the inherited list. Reject unknown modes and invalid empty required fields. Keep required search guards, ABI settings and private paths outside this override. For zlib, common `-O2` followed by role flags gives `-O2 -fPIC` for primary and `-O2 -ffunction-sections -fdata-sections` for MCU before toolchain and role flags are taken into account.

## Dependency resolution

| Field | Resolution |
|---|---|
| BUILD_DEPENDS | Binary names inherit the consumer role and resolve in the same platform and compatible ABI. Install the declared closure before configure |
| DEPENDS | Resolve in the binary's installation role and emit ordinary binary names and version constraints into IPK metadata |
| HOST_DEPENDS | Resolve native tools through the host registry, with separately fingerprinted native dependencies |
| ARTIFACT_DEPENDS | Resolve `source@role:export` within the platform to an immutable exported file and manifest |

Register each binary under its role with exactly one source instance as producer. For a virtual name, prefer a real binary of that name when present and otherwise require a unique or explicitly pinned compatible provider. Validate conflicts and missing providers in the requested closure, independent of include order. Same-source runtime siblings constrain versions and require no self-build edge. Walk the reachable build, host and artifact graph before emitting executable work. Print qualified cycles with edge types. Check binary runtime cycles separately as described in [IPK design](IPK-DESIGN.md#graph-contract).

Exports are declared basenames under BUILD_DIR. Check regular-file type and containment, then publish validated bytes with producer identity, name, mode, size and checksum in a manifest. Require `:export` even for a single output. `artifact-path` resolves a declared import for the current instance. Consumers fingerprint the imported content and receive an immutable path at execution. Cross-role binary linking or staging imports are errors. See [the firmware example](ROLES-AND-INSTANCES.md#include-mcu-firmware-in-a-linux-rootfs).

An instance with an empty PACKAGES list can publish exports without producing IPKs. For a bare goal, the corresponding publication milestone completes once declared outputs are validated and published. Runtime install requires a declared main runtime package and a role with a runtime root. Staging install checks the role capability and its selected binary roots.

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
EXPAT_CONF_OPTS := --disable-openssl --enable-static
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
VIEWER_HOST_DEPENDS := host-codegen
VIEWER_CONF_OPTS := -DBUILD_TESTING=OFF
$(eval $(call register-package,viewer))
```

## Rule generation and interface

In stage 1, read all source definitions and validate metadata. Collect available instances and their role-scoped binary producers. Resolve references after every definition is registered. In stage 2, validate requested roles, graph cycles and artifacts, then emit explicit rules, aliases and inspection targets. Resolve unsupported requests with registry-based diagnostics while allowing unrelated work on the selected platform.

```makefile
package-roles = $(if $(filter undefined,$(origin $(1)_ROLES)),primary,$($(1)_ROLES))
package-active-roles = $(filter $(PLATFORM_ROLES),$(call package-roles,$(1)))

# Illustrative registration after metadata validation.
$(foreach role,$(call package-active-roles,ZLIB),$(eval $(call register-package-instance,zlib,$(role))))

define emit-build
.PHONY: $(1)@$(2)-build
$(1)@$(2)-build: $(3)/.stamp_built
$(3)/.stamp_built: private INSTANCE := $(1)@$(2)
$(3)/.stamp_built: $(3)/.stamp_configured
	$$(call compile-and-validate,$$(INSTANCE))
	touch "$$@.tmp" && mv "$$@.tmp" "$$@"
endef
```

The emitter receives source, role and keyed build directory. `eval` expands its argument then parses the result. Expand the emitter's arguments immediately and defer recipe calls and automatic variables with doubled dollars. Bind context to actual recipe targets using private assignments or explicit recipe environments. Use real manifests as prerequisites and take the instance lock before writes.

| Target | Contract |
|---|---|
| `zlib`, `zlib@primary` | Prepare, configure, build, privately install, publish full IPK split and declared exports |
| `zlib@mcu`, `zlib-all-roles` | Build the explicit role or the supported-and-available intersection |
| `zlib@primary-prepare`, `zlib@primary-configure`, `zlib@mcu-configure`, `zlib@mcu-build` | Stop at the named stage including prerequisites |
| `zlib@mcu-ipk` | Publish binary outputs and updated feed |
| `zlib@mcu-install-staging` | Install the selected development closure into an isolated offline root |
| `zlib@primary-install-target` | Request the main runtime package and its closure in the selected profile root |
| `zlib@mcu-clean`, `zlib@mcu-rebuild`, `zlib@mcu-reconfigure` | Clean owned scratch, restart compile, or reset configure and downstream stages |
| `zlib@mcu-info`, `zlib@mcu-depends`, `zlib@mcu-rdepends` | Explain context and forward or reverse qualified edges |
| `help`, `config`, `list`, `depgraph` | Probe-free discovery |
| `check` | Probe primary by default and auxiliary contexts when explicitly requested |
| `feed-index`, `staging-list`, `target-list` | Validate an index or report a selected role's installed state |
| `rootfs`, `dist` | Request profile and image generations |

Unqualified lifecycle aliases route to primary where it exists. An auxiliary-only source requires an explicit role or all-roles selection. An empty all-roles intersection diagnoses the platform and supported roles. Reserve global goals and lifecycle and aggregate suffixes from source names. Use lowercase ASCII roles starting with a letter followed by letters or digits, keeping hyphens reserved for suffixes in qualified targets. Reject normalized variable-key collisions and duplicate generated names before publication of the graph. Use explicit registry-generated goals and check unmatched requested goals against the registry for diagnostics. Avoid catch-all pattern recipes. Capability checks run before accepting a requested installation goal.
