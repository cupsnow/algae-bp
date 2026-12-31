#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export BUILDDIR="$tmp/out" BUILDDIR2="$tmp/work" PKGDIR2="$tmp" SITE_FILE="$tmp/site.mk"
unset APP_PLATFORM PKGDIR
mkdir "$tmp/busybox"
touch "$tmp/busybox/.config" "$tmp/busybox/input"
cat > "$tmp/busybox/Makefile" <<'MAKE'
all:
	@test -z "$(DESTDIR)"
	@echo generated > result
install:
	@cp result "$(CONFIG_PREFIX)/installed"
MAKE
build() { make -f Makefile_buildsys "$@"; }
reject() { if build "$@" >"$tmp/log" 2>&1; then echo "Unexpected success $*"; exit 1; fi; }
(unset BUILDDIR BUILDDIR2 PKGDIR2; build config) > "$tmp/defaults"
grep -Fxq "PKGDIR=$PWD/package [file]" "$tmp/defaults"
grep -Fxq "BUILDDIR=$PWD/build-v2 [file]" "$tmp/defaults"
grep -Fxq "BUILDDIR2=$(dirname "$PWD")/build-v2 [file]" "$tmp/defaults"
grep -Fxq "zlib_BUILDDIR=$(dirname "$PWD")/build-v2/work/zlib [file]" "$tmp/defaults"
grep -Fxq "OUTPUT_DIR=$(dirname "$PWD")/build-v2/output [file]" "$tmp/defaults"
grep -Fxq "PROJECT_FILE=$PWD/buildsys.json [file]" "$tmp/defaults"
build busybox
echo 'APP_PLATFORM ?= qemuarm64' > "$SITE_FILE"
build config > "$tmp/site-config"
grep -Fxq 'APP_PLATFORM=qemuarm64 [file]' "$tmp/site-config"
grep -Fxq "zlib_BUILDDIR=$BUILDDIR2/qemuarm64/primary/work/zlib [file]" "$tmp/site-config"
APP_PLATFORM=ub20 build config > "$tmp/env-config"
grep -Fxq 'APP_PLATFORM=ub20 [environment]' "$tmp/env-config"
test ! -e "$BUILDDIR"
copy="$BUILDDIR2/work/busybox/src"
test -e "$copy/input"
test ! -e "$tmp/busybox/result"
rm "$tmp/busybox/input"
build APP_PLATFORM= busybox
test ! -e "$copy/input"
dest="$tmp/test install"
mkdir "$dest"
touch "$dest/keep"
build APP_PLATFORM=ub20 busybox_CONFIG= busybox busybox@primary@install DESTDIR="$dest"
test -f "$dest/installed"
test -f "$dest/keep"
test -f "$BUILDDIR2/ub20/primary/work/busybox/src/result"
reject APP_PLATFORM=unknown busybox
reject BUILDDIR2= busybox
reject APP_PLATFORM= busybox@primary
reject APP_PLATFORM=ub20 busybox@mcu
reject busybox@install
reject busybox@install DESTDIR=/
reject busybox@install DESTDIR="$tmp/busybox"
reject busybox_BUILDDIR="$tmp/busybox/work" busybox
reject APP_PLATFORM=qemuarm64 CROSS_COMPILE=/missing/ busybox
reject busybox_BUILDDIR="$tmp/shared" zlib_BUILDDIR="$tmp/shared" busybox zlib

# Invalid graphs must fail before starting any producer.
reject APP_PLATFORM=ub20 hello_DEPS=missing hello
grep -q 'Unknown dependency' "$tmp/log"
reject APP_PLATFORM=ub20 hello_DEPS=zlib zlib_DEPS=hello hello
grep -q 'Dependency cycle' "$tmp/log"
test ! -e "$BUILDDIR2/ub20/primary/work/hello"

# The default project exercises the local Make class and IPK + overlay flow.
export OUTPUT_DIR="$tmp/delivery"
build APP_PLATFORM=ub20 dist
view="$OUTPUT_DIR/ub20/current"
ipk=$(echo "$view"/packages/primary/hello_*.ipk)
test "$("$view/rootfs/usr/bin/hello")" = 'Hello from Algae!'
test ! -e package/hello/hello
ar p "$ipk" data.tar.gz | tar -xzO ./usr/bin/hello | cmp - "$view/rootfs/usr/bin/hello"
ar p "$ipk" control.tar.gz | tar -xzO ./control | grep -Fxq 'Package: hello'
sha256sum "$ipk" > "$tmp/hash"
build APP_PLATFORM=ub20 dist
sha256sum -c "$tmp/hash"
previous=$(readlink "$view")
sed 's@usr/bin/hello@usr/bin/absent@' buildsys.json > "$tmp/bad.json"
reject APP_PLATFORM=ub20 PROJECT_FILE="$tmp/bad.json" dist
grep -q 'Missing or unsafe required path' "$tmp/log"
test "$(readlink "$view")" = "$previous"
reject APP_PLATFORM= dist

# A new component can reuse the Make class with nonstandard targets.
mkdir "$tmp/local"
cat > "$tmp/local/Makefile" <<'MAKE'
compile:
	@test -f "$(BUILD_SYSROOT)/usr/bin/hello"
	@echo built > product
deploy:
	@cp product "$(ROOT)/deployed"
MAKE
cat >> "$SITE_FILE" <<'MAKE'
packages += local
local_DIR ?= $(PKGDIR2)/local
local_DEPS ?= hello
local_BUILD_TARGET ?= compile
local_INSTALL_TARGET ?= deploy
local_INSTALL_VAR ?= ROOT
MAKE
build APP_PLATFORM=ub20 local@install DESTDIR="$tmp/local install"
test -f "$tmp/local install/deployed"
test ! -e "$tmp/local install/usr/bin/hello"
test ! -e "$tmp/local/product"

# A custom package can implement every stage directly in Make.
cat >> "$SITE_FILE" <<'MAKE'
packages += hooks
hooks_DIR ?= $(PKGDIR2)/local
hooks_DEPS ?= hello
define hooks_CONFIGURE_CMDS
    test -f "$(BUILD_SYSROOT)/usr/bin/hello"
    test "$$PKG_CONFIG_SYSROOT_DIR" = "$(BUILD_SYSROOT)"
    test -f "$(SOURCE_DIR)/Makefile"
    echo configured > configured
endef
define hooks_BUILD_CMDS
    cp configured product
endef
define hooks_INSTALL_CMDS
    cp product "$(INSTALL_ROOT)/custom"
endef
MAKE
export APP_PLATFORM=ub20
hooks="$BUILDDIR2/ub20/primary/work/hooks/src"
build -n hooks > "$tmp/plan"
test ! -e "$hooks"
build hooks@primary@configure
test -f "$hooks/configured"
test ! -e "$hooks/product"
build hooks@build
test -f "$hooks/product"
build hooks@clean
test ! -e "$hooks"
build hooks@rebuild hooks@install DESTDIR="$tmp/test hooks"
test -f "$tmp/test hooks/custom"
test ! -e "$tmp/test hooks/usr/bin/hello"
reject hooks@clean hooks@build

# Ordinary rules included after buildsys keep Make's default behavior.
cat > "$tmp/extra.mk" <<'MAKE'
help: ordinary
.PHONY: ordinary
ordinary:
	@cd /
	@test "$$PWD" = "$(CURDIR)"
	@test -z "$$ALGAE_PACKAGE_SCRIPT"
MAKE
build -f "$tmp/extra.mk" help
build -j4 hello hello@primary hello@primary@build > "$tmp/aliases"
test "$(grep -c '^ub20/primary ' "$tmp/aliases")" -eq 1
