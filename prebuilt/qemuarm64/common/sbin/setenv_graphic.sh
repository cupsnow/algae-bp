#!/bin/sh

log_d() {
  echo "[$(date)][Debug] $*"
}

existed_path() {
  _lo_path=$1
  _lo_tgt=$2
  _lo_ret=1
  case ":${_lo_path}:" in
  *":${_lo_tgt}:"*)
    _lo_ret=0
    ;;
  esac
  return ${_lo_ret}
}

# remove_path "PATH" "target"
remove_path() {
  _lo_path=$1
  _lo_tgt=$2
  _lo_ret=1
  case ":$_lo_path:" in
  *":${_lo_tgt}:"*)
    _lo_path=":${_lo_path}:"
    _lo_path="${_lo_path%%":${_lo_tgt}:"*}:${_lo_path#*":${_lo_tgt}:"}"
    _lo_path="${_lo_path#:}"
    _lo_path="${_lo_path%:}"
    _lo_ret=0
    ;;
  esac
  echo "$_lo_path"
  return $_lo_ret
}

remove_path_multi() {
  _lo_path2=$1
  _lo_ret2=1
  while _lo_path2="$(remove_path $_lo_path2 $2)"; do _lo_ret2=0; done
  echo $_lo_path2
  return $_lo_ret2
}

_pri_nfsroot=
get_nfsroot() {
  if [ -n "$_pri_nfsroot" ]; then
    echo "${_pri_nfsroot}"
    return 0
  fi
  _lo_candi=
  _lo_candi="${_lo_candi} /media /mnt"
  _lo_candi="${_lo_candi} /run /var/run /tmp"
  for i in $_lo_candi; do
    if [ -d "$i" ]; then
      _pri_nfsroot="${i}"
      echo "${_pri_nfsroot}"
      return 0
    fi
  done
  return 1
}

test() {
  remove_path_multi "dir1:dir2:dir2:dir3" "dir1" || echo n
  remove_path_multi "dir1:dir2:dir2:dir3" "dir2" || echo n
  remove_path_multi "dir1:dir2:dir2:dir3" "dir3" || echo n
  remove_path_multi "dir1:dir2:dir2:dir3" "dir4" || echo n
}

case $1 in
test)
  _pri_applet=$1
  "$@"
  exit
  ;;
esac;

_pri_nfsdw="$(get_nfsroot)/dw"
_pri_nfsalgaews="$(get_nfsroot)/02_dev/algae-ws"
_pri_mesa3dws=${_pri_nfsalgaews}/build/mesa3d-stack-qemuarm64

_pri_sysroot=${_pri_nfsalgaews}/build/sysroot-qemuarm64
_pri_sysroot_py=${_pri_nfsalgaews}/algae-bp/destdir-cpython
_pri_sysroot_mesa3d="${_pri_mesa3dws}/root"
_pri_mesa3d_preset="${_pri_mesa3d_preset:-sw}"

envbase() {
  [ ! -d "$BUILD_SYSROOT" ] || { echo "Already defined BUILD_SYSROOT=$BUILD_SYSROOT"; return 0; }

  BUILD_SYSROOT=${_pri_sysroot}
  [ -d "$BUILD_SYSROOT" ] || { echo "$BUILD_SYSROOT not mount"; return 1; }

  LD_LIBRARY_PATH=${LD_LIBRARY_PATH:+$LD_LIBRARY_PATH:}${BUILD_SYSROOT}/usr/lib64:${BUILD_SYSROOT}/usr/lib
  LD_LIBRARY_PATH=${LD_LIBRARY_PATH:+$LD_LIBRARY_PATH:}${BUILD_SYSROOT}/lib64:${BUILD_SYSROOT}/lib
  LD_LIBRARY_PATH=${LD_LIBRARY_PATH:+$LD_LIBRARY_PATH:}${BUILD_SYSROOT}/lib/systemd

  if [ -n "${_pri_sysroot_py}" ]; then
    LD_LIBRARY_PATH=${LD_LIBRARY_PATH:+$LD_LIBRARY_PATH:}${_pri_sysroot_py}/usr/lib
  fi

  export LD_LIBRARY_PATH

  PATH=${PATH:+$PATH:}${BUILD_SYSROOT}/usr/bin:${BUILD_SYSROOT}/sbin:${BUILD_SYSROOT}/bin
  if [ -n "${_pri_sysroot_py}" ]; then
    PATH=${PATH:+$PATH:}${_pri_sysroot_py}/usr/bin
  fi

  if [ -n "${_pri_sysroot_mesa3d}" ]; then
    PATH=${PATH:+$PATH:}${_pri_sysroot_mesa3d}/usr/bin
  fi

  export PATH
  export BUILD_SYSROOT
  echo "BUILD_SYSROOT=$BUILD_SYSROOT"
}

mesa3denv() {
  [ -d "${_pri_sysroot_mesa3d}" ] || { echo "miss ${_pri_sysroot_mesa3d}"; return 1; }
  _pri_mesa_lib="${_pri_sysroot_mesa3d}/usr/lib"
  [ -r "$_pri_mesa_lib/libEGL.so.1" ] || { echo "missing $_pri_mesa_lib/libEGL.so.1"; return 1; }
  # Prefer the staged Mesa even when envbase reused a prior sysroot setup.
  _pri_other_libs=$(remove_path_multi "${LD_LIBRARY_PATH:-}" "$_pri_mesa_lib") || :
  export LD_LIBRARY_PATH="$_pri_mesa_lib${_pri_other_libs:+:$_pri_other_libs}"

  unset LIBGL_ALWAYS_SOFTWARE
  unset GALLIUM_DRIVER

  unset MESA_LOADER_DRIVER_OVERRIDE
  unset PVR_I_WANT_A_BROKEN_VULKAN_DRIVER

  unset EGL_LOG_LEVEL VK_LOADER_DEBUG
  # export EGL_LOG_LEVEL=debug
  # export VK_LOADER_DEBUG=warn,error

  if [ "${_pri_mesa3d_preset}" = "bp" ]; then
    export RUSTICL_ENABLE=llvmpipe
    export EGL_PLATFORM=surfaceless
    export MESA_LOADER_DRIVER_OVERRIDE=zink
    export PVR_I_WANT_A_BROKEN_VULKAN_DRIVER=1
    sed "s|/usr/lib/|${_pri_sysroot_mesa3d}/usr/lib/|g" \
        "${_pri_sysroot_mesa3d}/usr/share/vulkan/icd.d/powervr_mesa_icd.aarch64.json" \
        > "/tmp/powervr_mesa_icd.aarch64.json" \
      || return 1
    export VK_DRIVER_FILES="/tmp/powervr_mesa_icd.aarch64.json"
    export GBM_BACKENDS_PATH=${_pri_sysroot_mesa3d}/usr/lib/gbm
  else # elif [ "${_pri_mesa3d_preset}" = "sw" ]; then
    export LIBGL_ALWAYS_SOFTWARE=true
    export GALLIUM_DRIVER=llvmpipe
    export RUSTICL_ENABLE=llvmpipe
    export EGL_PLATFORM=surfaceless
    sed "s|/usr/lib/|${_pri_sysroot_mesa3d}/usr/lib/|g" \
        "${_pri_sysroot_mesa3d}/usr/share/vulkan/icd.d/lvp_icd.aarch64.json" \
        > "/tmp/lvp_icd.aarch64.json" \
      || return 1
    export VK_DRIVER_FILES="/tmp/lvp_icd.aarch64.json"
    export GBM_BACKENDS_PATH=${_pri_sysroot_mesa3d}/usr/lib/gbm
  fi
  cat <<EOINFO
mesa3d ${_pri_mesa3d_preset}
LIBGL_ALWAYS_SOFTWARE=${LIBGL_ALWAYS_SOFTWARE}
GALLIUM_DRIVER=${GALLIUM_DRIVER}
RUSTICL_ENABLE=${RUSTICL_ENABLE}
EGL_PLATFORM=${EGL_PLATFORM}
MESA_LOADER_DRIVER_OVERRIDE=${MESA_LOADER_DRIVER_OVERRIDE}
PVR_I_WANT_A_BROKEN_VULKAN_DRIVER=${PVR_I_WANT_A_BROKEN_VULKAN_DRIVER}
VK_DRIVER_FILES=${VK_DRIVER_FILES}
GBM_BACKENDS_PATH=${GBM_BACKENDS_PATH}
EOINFO
}

pyvenv() {
  ! type -P deactivate || { echo "Already found deactivate"; return 0; }

  VENVDIR=${_pri_nfsdw}/bpenv/venv
  [ -e "$VENVDIR/bin/activate" ] || { echo "$VENVDIR/bin/activate not ready"; return 1; }

  . $VENVDIR/bin/activate
  echo "python venv ready ($VENVDIR)"
}

envbase || { return 1; }
pyvenv || { return 1; }
mesa3denv || { return 1; }

