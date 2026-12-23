#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export BUILDDIR="$tmp/out" BUILDDIR2="$tmp/work" PKGDIR2="$tmp" SITE_FILE="$tmp/site.mk"
unset APP_PLATFORM PKGDIR
echo 'APP_PLATFORM ?= qemuarm64' > "$SITE_FILE"
mkdir "$tmp/busybox"
touch "$tmp/busybox/.config" "$tmp/busybox/input"
cat > "$tmp/busybox/Makefile" <<'MAKE'
all:
	@test -z "$(DESTDIR)"
	@echo generated > result
install:
	@cp result "$(CONFIG_PREFIX)/installed"
MAKE
build() { make -f Makefile.buildsys "$@"; }
reject() { if build "$@" >"$tmp/log" 2>&1; then echo "Unexpected success $*"; exit 1; fi; }
(unset BUILDDIR BUILDDIR2 PKGDIR2; build config) > "$tmp/defaults"
grep -Fxq "PKGDIR=$PWD/package [file]" "$tmp/defaults"
grep -Fxq "BUILDDIR=$PWD/build-v2 [file]" "$tmp/defaults"
grep -Fxq "BUILDDIR2=$PWD/../build-v2 [file]" "$tmp/defaults"
grep -Fxq "zlib_BUILDDIR=$PWD/../build-v2/upstream/zlib [file]" "$tmp/defaults"
build busybox
test ! -e "$BUILDDIR"
copy="$BUILDDIR2/upstream/busybox/src"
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
reject busybox@primary
reject APP_PLATFORM=ub20 busybox@mcu
reject busybox@install
reject busybox@install DESTDIR=/
reject busybox@install DESTDIR="$tmp/busybox"
reject busybox_BUILDDIR="$tmp/busybox/work" busybox
reject APP_PLATFORM=qemuarm64 CROSS_COMPILE=/missing/ busybox
reject busybox_BUILDDIR="$tmp/shared" zlib_BUILDDIR="$tmp/shared" busybox zlib
