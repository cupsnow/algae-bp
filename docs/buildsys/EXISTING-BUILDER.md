# Existing builder

This checkout was reviewed by reading source and documentation. The root Makefile is the existing build entry point. It includes builder/proj.mk and optional site.mk, defaults APP_PLATFORM to bp, derives APP_ATTR from the platform plus coreutils, and maps both bp and qemuarm64 to APP_BUILD=aarch64. The common APP_BUILD value can put recipes such as zlib in the same writable build directory.

| Look for | Current behavior |
| --- | --- |
| [Root Makefile](../../Makefile), build settings | Uses toolchain and package search paths including BUILD_SYSROOT and optional BUILD_STAGINGROOT. Some cross-toolchain probes occur during parsing. |
| [builder/proj.mk](../../builder/proj.mk), DEF_DESTDEP | Creates a private install tarball and adds extraction and dependency-install targets. Extraction into a shared root carries no package ownership records. |
| Root Makefile, expat_defconfig and dbus_defconfig | Expat uses configure and Make. D-Bus uses Meson and Ninja with a generated cross file. dbus_DEP lists expat for legacy dependency installation. Direct configure depends on its cross file and Python environment. |
| [builder/build-ipk.py](../../builder/build-ipk.py) and [IPK trial](../ipk.md) | The legacy expat_ipk and dbus_ipk targets repackage the runtime portions of their install archives. The script recognizes these two inputs. |
| Root Makefile, opkg and opkg_install | Builds from sibling sources, with libarchive and libsolv in the legacy dependency declarations. These separate rules do not make opkg the installer for legacy dist or IPK creation. |
| Root Makefile, dist and dist_rootfs phases | Dispatches to platform recipes that assemble rootfs, boot files and images. The separate `ipk` goal creates the Expat and D-Bus IPKs. See the [QEMU bring-up log](../qemuarm64-devlog.md) for runtime context. |

The earlier [build system requirements](../buildsystem.md) describe project.json policy, package.json inventories and separate development and runtime roots. Use those requirements when evaluating migration parity.
