MESON ?= $(if $(wildcard $(PROJDIR)/.venv/bin/meson),$(PROJDIR)/.venv/bin/meson,meson)

define meson_CONFIGURE
set -- setup . "$$source"
if [ -n "$$BUILD_SYSROOT" ]; then
    set -- "$$@" --prefix=/usr --libdir=lib
    if [ -n "$$CROSS_COMPILE" ]; then
        printf '%s\n' '[binaries]' "c = '$$CC'" "cpp = '$$CXX'" "ar = '$$AR'" \
            "strip = '$$STRIP'" "pkg-config = 'pkg-config'" \
            '[properties]' "sys_root = '$$BUILD_SYSROOT'" \
            "pkg_config_libdir = '$$PKG_CONFIG_LIBDIR'" \
            '[host_machine]' "system = 'linux'" "cpu_family = 'aarch64'" \
            "cpu = 'aarch64'" "endian = 'little'" > cross.ini
        set -- "$$@" --cross-file cross.ini
    fi
fi
"$(MESON)" "$$@" $(call field,CONFIGURE_ARGS)
endef

meson_BUILD = "$(MESON)" compile $(call field,BUILD_TARGET)
meson_INSTALL = "$(MESON)" install --no-rebuild --destdir "$$INSTALL_ROOT"
