define cmake_CONFIGURE
set -- -G 'Unix Makefiles'
if [ -n "$$BUILD_SYSROOT" ]; then
    set -- "$$@" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        "-DCMAKE_PREFIX_PATH=$$BUILD_SYSROOT/usr"
    if [ -n "$$CROSS_COMPILE" ]; then
        sdk=$$("$$CC" -print-sysroot)
        if [ ! -d "$$sdk" ] || [ "$$sdk" = / ]; then
            echo "Invalid cross sysroot: $$sdk" >&2; exit 1
        fi
        set -- "$$@" -DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR=aarch64 \
            "-DCMAKE_FIND_ROOT_PATH=$$BUILD_SYSROOT;$$sdk" \
            -DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER \
            -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY \
            -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY \
            -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY
    fi
fi
cmake "$$@" $(call field,CONFIGURE_ARGS) "$$source"
endef
