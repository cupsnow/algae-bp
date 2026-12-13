# Run only from the check recipe. Never run the compiled program.
set -eu

fail() {
    printf 'check [%s]: %s\n' "$platform" "$*" >&2
    exit 1
}

if [[ $architecture == aarch64 && -z $prefix ]]; then
    [[ -n $sdk ]] || fail 'Set TOOLCHAIN_PATH or CROSS_COMPILE for AArch64 gcc'
    shopt -s nullglob
    candidates=("$sdk"/bin/*-gcc "$sdk"/*-gcc)
    case ${#candidates[@]} in
        0) fail "Missing AArch64 gcc under $sdk. Set TOOLCHAIN_PATH or CROSS_COMPILE" ;;
        1) cc=${candidates[0]} ;;
        *) fail "Multiple gcc candidates under $sdk. Set CROSS_COMPILE" ;;
    esac
else
    cc=${prefix}gcc
    if [[ $architecture == aarch64 && $cc != */* && -n $sdk ]]; then
        PATH="$sdk/bin:$sdk${PATH:+:$PATH}"
    fi
fi

if [[ $cc != */* && -z $PATH ]]; then
    fail "Missing compiler $cc. Check CROSS_COMPILE and PATH"
fi
compiler=$(type -P -- "$cc") || fail "Missing compiler $cc. Check CROSS_COMPILE and PATH"
[[ -f $compiler && -x $compiler ]] || fail "Compiler is not executable: $compiler"
tuple=$("$compiler" -dumpmachine) || fail "$compiler -dumpmachine failed"
expected=$architecture
if [[ $architecture == ub20 ]]; then
    expected=$HOSTTYPE
fi
case $tuple in
    "$expected"-linux-*|"$expected"-*-linux-*) ;;
    *) fail "$compiler reports $tuple, expected $expected Linux" ;;
esac

root=$requested_root
if [[ -z $root ]]; then
    root=$("$compiler" -print-sysroot) || fail "$compiler -print-sysroot failed"
fi
if [[ $architecture == aarch64 ]]; then
    [[ -n $root && ! $root -ef / ]] || fail "Unsafe cross sysroot '$root'. Set TOOLCHAIN_SYSROOT"
fi
root=${root:-/}
[[ $root == /* && -d $root ]] || fail "Invalid sysroot: $root"
[[ -d $sources ]] || fail "Missing SOURCE_DIR: $sources"

ld=$("$compiler" -print-prog-name=ld) || fail "Cannot query linker for $compiler"
linker=$(type -P -- "$ld") || fail "Missing linker: $ld"
[[ -f $linker && -x $linker ]] || fail "Linker is not executable: $linker"
"$compiler" --sysroot="$root" -x c - -o /dev/null <<<'#include <stdio.h>
int main(void) { return puts("check"); }' || fail "C compile/link failed for $compiler with sysroot $root"

printf 'APP_PLATFORM=%s\nCC=%s\nTARGET=%s\nTOOLCHAIN_SYSROOT=%s\nLD=%s\n' \
    "$platform" "$compiler" "$tuple" "$root" "$linker"
