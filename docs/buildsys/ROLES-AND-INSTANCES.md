# Roles and package instances

This is the proposed v2 workflow. The current standalone prototype implements help, config, list and compiler checks. Package commands and recipes below describe future behavior.

Linux applications and auxiliary firmware can use the same zlib source while requiring different object formats, headers, compiler options and installation roots. Register zlib once and schedule only the instances requested directly or through dependencies.

| Entity | Meaning |
|---|---|
| Platform | Product or native configuration selected by `APP_PLATFORM`, with board attributes, hardware, roles and image policy |
| Role | Flat execution context within a platform, with compiler selection, CPU and ABI flags, SDK, linker settings and installation capabilities |
| Toolchain | Reusable compiler and SDK definition with architecture, target OS, prefix, paths, sysroot, assembler, linker and binary utilities |
| Source package | Reusable definition of source, version, supported roles, classes, dependencies, install recipes and outputs |
| Package instance | Scheduling unit identified by platform, role and source package |
| Binary package | Named, versioned installable IPK owned by an instance, resolved within a compatible role feed |
| Host context | Native build tools such as host-opkg, host-zlib and host-codegen, keyed by host compatibility and build inputs |

`bp/primary/zlib`, `bp/mcu/zlib`, `qemuarm64/primary/zlib` and `ub20/primary/zlib` are four logical instances. The native ub20 product still has its own product packages, feeds and installation roots. A host generator uses native dependencies, native library search and a build-only PATH. See [platform configuration and directory ownership](ARCHITECTURE.md).

```mermaid
flowchart TD
  Z[One zlib source definition] --> L["zlib@primary"]
  Z --> M["zlib@mcu"]
  L --> LP[Linux shared and static libraries]
  M --> MP[MCU static archive]
  LP --> LD[Primary private DESTDIR]
  MP --> MD[MCU private DESTDIR]
  LD --> LF[Primary IPKs and feed]
  MD --> MF[MCU development IPK and feed]
  LF --> LS[Primary development staging]
  MF --> MS[MCU development staging]
```

## Register zlib once

Source inspection used the sibling zlib 1.3.2 checkout. The legacy recipe passes `CROSS_PREFIX` and a platform-specific `CFLAGS` to zlib's own configure script. The script accepts `--shared` and `--static`, runs compiler feature probes and can fall back to static if shared linking fails. Validate the shared outputs explicitly. Upstream's static target still includes example links, and its archive object list includes gzip file APIs. Build the Linux library targets explicitly and avoid running upstream test programs on the host.

The following recipe sketches a streaming-only MCU port with the generic class. On Linux, zlib uses its own configure script through the make class. The package API supplies absolute paths, effective tools and flags to recipes. The MCU class uses explicit archive commands, so it requires no configure options.

```makefile
# buildsys/packages/zlib/zlib.mk
ZLIB_SOURCE_DIR := $(SOURCE_DIR)/zlib
ZLIB_VERSION := 1.3.2
ZLIB_RELEASE := 1
ZLIB_DESCRIPTION := Compression library
ZLIB_LICENSE := Zlib
ZLIB_ROLES := primary mcu

ZLIB_CFLAGS := -O2
ZLIB_CLASS_primary := make
ZLIB_CFLAGS_primary := -fPIC
ZLIB_CONF_OPTS_primary := --prefix=/usr --libdir=/usr/lib --mandir=/usr/share/man --shared
ZLIB_MAKE_ARGS_primary := libz.a libz.so.$(ZLIB_VERSION)
ZLIB_INSTALL_ARGS_primary := LDCONFIG=:
ZLIB_EXCLUDE_FILES_primary := usr/share/man/man3/zlib.3
ZLIB_PACKAGES_primary := zlib zlib-dev zlib-staticdev
ZLIB_FILES_primary := usr/lib/libz.so.*
ZLIB_DEV_FILES_primary := usr/include/zlib.h usr/include/zconf.h \
                         usr/lib/libz.so usr/lib/pkgconfig/zlib.pc
ZLIB_STATICDEV_FILES_primary := usr/lib/libz.a
ZLIB_DEV_DEPENDS_primary := zlib
ZLIB_STATICDEV_DEPENDS_primary := zlib-dev

define ZLIB_CONFIGURE_CMDS_primary
	cd "$(BUILD_DIR)" && CC="$(CC)" AR="$(AR)" RANLIB="$(RANLIB)" NM="$(NM)" \
	    CROSS_PREFIX="$(CROSS_COMPILE)" CHOST="$(TARGET_TUPLE)" \
	    CFLAGS="$(CFLAGS)" LDFLAGS="$(LDFLAGS)" "$(SRC_DIR)/configure" $(CONF_OPTS)
endef

ZLIB_CLASS_mcu := generic
ZLIB_CFLAGS_mcu := -ffunction-sections -fdata-sections
ZLIB_CPPFLAGS_mcu := -DZ_SOLO
ZLIB_PACKAGES_mcu := zlib-dev
ZLIB_DEV_FILES_mcu := usr/include/zlib.h usr/include/zconf.h usr/lib/libz.a

ZLIB_MCU_CORE := adler32 crc32 deflate infback inffast inflate inftrees trees zutil

define ZLIB_BUILD_CMDS_mcu
	set -eu; cd "$(BUILD_DIR)"; rm -f libz.a; \
	for unit in $(ZLIB_MCU_CORE); do \
	    $(CC) $(CPPFLAGS) $(CFLAGS) -c "$(SRC_DIR)/$$unit.c" -o "$$unit.o"; \
	done; \
	$(AR) rc libz.a $(addsuffix .o,$(ZLIB_MCU_CORE)); $(RANLIB) libz.a
endef

define ZLIB_INSTALL_PRIVATE_DESTDIR_CMDS_mcu
	install -Dm644 "$(SRC_DIR)/zlib.h" "$(DESTDIR)/usr/include/zlib.h"
	install -Dm644 "$(SRC_DIR)/zconf.h" "$(DESTDIR)/usr/include/zconf.h"
	install -Dm644 "$(BUILD_DIR)/libz.a" "$(DESTDIR)/usr/lib/libz.a"
endef

$(eval $(call register-package,zlib))
```

The make class builds in its configured object directory and invokes upstream install with the private DESTDIR. Derive the versioned shared library target from the pinned source when updating the example. Pass CHOST only for cross builds. It sets the upstream target machine and rewrites CROSS_PREFIX to the tuple prefix, so pass the resolved CC, AR, RANLIB and NM explicitly for nonstandard SDK paths. In implicit native mode both cross inputs are empty. Pass effective explicit tools and flags through the class and verify generated zconf.h, library links and the staged pkg-config prefix. The recipe excludes the installed manual from this initial split and suppresses upstream ldconfig during private installation. The splitter validates the complete payload before publication.

The MCU sketch uses the inspected Makefile.in core object list (OBJZ) and omits OBJG, which also contains the buffer convenience functions compress and uncompress. `Z_SOLO` requires caller-supplied zalloc and zfree for streaming. Consumers must compile with matching `-DZ_SOLO` in this draft. Verify the pinned zconf.h and decide whether to publish a generated header or compatible pkg-config metadata to carry that contract. Verify the SDK's freestanding headers, memory routines and any emitted libc/compiler helper symbols. Inspect undefined symbols and archive attributes with the selected SDK and link a streaming round-trip fixture with the real startup files, linker script and CPU, float and instruction-set settings. Measure archive and linked code size, window memory, heap and stack. If firmware requires gzip file APIs, validate its libc, filesystem, POSIX calls and stubs separately. GNU Make's `--static` configure input alone only controls shared library selection. These MCU checks remain pending.

## Request and install instances

The intersection of package and platform role lists determines availability. `bp` in this example provides both roles and `qemuarm64` only primary. Expat can omit its role list because it defaults to primary. An auxiliary-only source such as sensor-fw requires an explicit role.

```bash
make -f Makefile.new APP_PLATFORM=bp zlib@primary
make -f Makefile.new APP_PLATFORM=bp zlib@mcu
make -f Makefile.new APP_PLATFORM=bp -j8 zlib@primary zlib@mcu
make -f Makefile.new APP_PLATFORM=bp zlib-all-roles
make -f Makefile.new APP_PLATFORM=bp zlib@primary-install-staging
make -f Makefile.new APP_PLATFORM=bp zlib@mcu-install-staging
```

A bare instance publishes its IPKs, with any necessary build dependencies staged privately. The last two commands request development closures in separate roots. The primary command requests zlib-dev and, for this example, zlib-staticdev as a declared development install selection. The MCU command requests only zlib-dev. See [installation commands and feed layout](IPK-DESIGN.md#role-feeds-and-zlib-splits) and the [target family](PACKAGE-API.md#rule-generation-and-interface).

## Resolve dependencies in the consumer role

```makefile
LINUX_APP_ROLES := primary
LINUX_APP_BUILD_DEPENDS := zlib-dev
LINUX_APP_DEPENDS := zlib

SENSOR_FW_ROLES := mcu
SENSOR_FW_BUILD_DEPENDS := zlib-dev
SENSOR_FW_HOST_DEPENDS := host-codegen
SENSOR_FW_ARTIFACTS := sensor-fw.bin
```

```mermaid
flowchart TD
  A["linux-app@primary"] --> B["zlib-dev@primary"]
  B --> C["producer zlib@primary"]
  D["sensor-fw@mcu"] --> E["zlib-dev@mcu"]
  E --> F["producer zlib@mcu"]
  D --> G[Native host-codegen]
```

The dependency name zlib-dev identifies a binary package. Role is inherited from the consumer. Producer lookup schedules the corresponding source instance and staging installs only the declared development closure. The host dependency resolves through the host registry.

## Include MCU firmware in a Linux rootfs

The MCU recipe builds against its staged zlib and writes the declared artifact at `$(BUILD_DIR)/sensor-fw.bin`. Register the MCU and packaging sources once each. The following adds the artifact edge and install method to the appropriate definitions, with normal version, source and license metadata supplied by those definitions.

```makefile
SENSOR_FW_CLASS := make
$(eval $(call register-package,sensor-fw))

SENSOR_FIRMWARE_CLASS := generic
SENSOR_FIRMWARE_ROLES := primary
SENSOR_FIRMWARE_ARTIFACT_DEPENDS := sensor-fw@mcu:sensor-fw.bin
SENSOR_FIRMWARE_PACKAGES := sensor-firmware
SENSOR_FIRMWARE_FILES := lib/firmware/sensor-fw.bin

define SENSOR_FIRMWARE_INSTALL_PRIVATE_DESTDIR_CMDS
	install -Dm644 "$(call artifact-path,sensor-fw@mcu:sensor-fw.bin)" \
	    "$(DESTDIR)/lib/firmware/sensor-fw.bin"
endef
$(eval $(call register-package,sensor-firmware))
```

```mermaid
flowchart LR
  Z["zlib@mcu"] --> S[MCU development staging]
  S --> F["sensor-fw@mcu"]
  F --> A[sensor-fw.bin and manifest]
  A --> P["sensor-firmware@primary"]
  P --> I[sensor-firmware IPK]
  I --> O[Native opkg with Linux profile]
  O --> R["/lib/firmware/sensor-fw.bin"]
```

`make -f Makefile.new APP_PLATFORM=bp sensor-firmware@primary-install-target` requests the Linux package. The MCU instance owns firmware compilation and its export. The Linux IPK owns the installed data path. Compare the installed file hash to the MCU manifest. The artifact checksum is a prerequisite input to the Linux package and can change independently of its source recipe.

## Parallel builds and diagnostics

Use the directory owners and generation locks in [Architecture](ARCHITECTURE.md#output-ownership). The two instances have separate compiler contexts, configuration and lifecycle stamps. A change to MCU flags leaves primary zlib and Linux link consumers reusable. A changed MCU firmware export invalidates the Linux firmware package that imports it.

| Error | Required diagnostic |
|---|---|
| Unknown role | Name the role and known platform role vocabulary |
| Role unavailable on platform | Name platform, requested role and available roles |
| Unsupported package role | Name source and supported roles |
| Missing auxiliary SDK | Identify platform, role, expected executable and override |
| Wrong compiler tuple or incompatible ABI | Give expected and observed tuple or ABI and failing probe |
| Missing development provider | Example `sensor-fw@mcu requires zlib-dev@mcu; no compatible producer registered` |
| Duplicate binary provider | Print binary, role and competing definitions |
| Cross-role link request | Identify both roles and direct the author to artifact imports for data transfer |
| Cycle | Print the full qualified path with edge types |
| Unsupported runtime install | Name the staging-only role and suggest `zlib@mcu-install-staging` |
| Conflicting overrides | Print both variables, values and Make origins |
| Incompatible IPK | Identify archive, architecture, manifest ABI and expected root |
| Missing artifact | Identify qualified producer, export and consumer |
| Unsafe cleanup | Print offending canonical path and expected owner |

## Frequently asked questions

**Does declaring multiple roles build them all?** Select a role explicitly, use the primary alias, or request the all-roles aggregate. Dependencies also schedule the required instances.

**Can two roles share the same compiler installation?** Yes. CPU flags, ABI, SDK inputs and role identity still determine separate mutable trees.

**Does MCU staging require an MCU rootfs or target opkg?** Native opkg installs development IPKs into an offline SDK root. A role declares runtime and rootfs capabilities separately.

**How should implementation begin?** Land the platform and context changes, then build a synthetic library twice using fake compiler wrappers. Use [the phase gates](ROADMAP.md) and [regression matrix](TESTING.md) before mounting the real MCU integration.
