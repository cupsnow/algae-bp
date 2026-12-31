# Stage each producer before the consumer's configure command.
define stage-inputs
export BUILD_SYSROOT="$$instance/staging/$@"
if [ -d "$$BUILD_SYSROOT" ] || [ -n "$(strip $(call deps,$@))" ]; then
    python3 buildsys/core/paths.py fresh staging "$@"
fi
for dep in $(call deps,$@); do
    input="$$instance/destdir/$$dep"
    python3 buildsys/core/paths.py check-merge "$$input" "$$BUILD_SYSROOT"
    cp -a -- "$$input/." "$$BUILD_SYSROOT/"
done
endef

define stage-flags
if [ -n "$$CROSS_COMPILE" ] || [ -n "$(strip $(call deps,$@))" ]; then
    export PKG_CONFIG_LIBDIR="$$BUILD_SYSROOT/usr/lib/pkgconfig:$$BUILD_SYSROOT/usr/share/pkgconfig"
    export PKG_CONFIG_SYSROOT_DIR="$$BUILD_SYSROOT"
fi
if [ -n "$(strip $(call deps,$@))" ]; then
    export CPPFLAGS="-I$$BUILD_SYSROOT/usr/include $$CPPFLAGS" LDFLAGS="-L$$BUILD_SYSROOT/usr/lib $$LDFLAGS"
fi
endef
