#!/bin/bash
# shellcheck disable=SC2120
#
# - to mount the host nfs, host config hint: /etc/exports
#         /home/joelai/Downloads 127.0.0.0/8(rw,sync,no_subtree_check,all_squash,anonuid=1000,anongid=1000,insecure)
# - qemu esc: ctrl-a x

log_d() {
  echo "[Debug] $*"
}

log_e() {
  echo "[ERROR] $*"
}

cmd_run() {
  log_d "Execute $*"
  "$@"
}

_pri_destdir="${QEMU_DESTDIR:-destdir/qemuarm64}"

# _lo_qemuargs_bootdisk="-drive id=boot,file=fat:rw:${_pri_destdir}/boot,format=raw,media=disk"
# _lo_qemuargs_rootdisk="-drive id=rootfs,file=${_pri_destdir}/rootfs.img,format=raw,media=disk,if=none -device virtio-blk-device,drive=rootfs"
_lo_qemuargs_bootdisk="-drive id=boot,file=fat:rw:${_pri_destdir}/boot,format=raw,if=none -device virtio-blk-device,drive=boot"
_lo_qemuargs_rootdisk="-drive id=rootfs,file=${_pri_destdir}/rootfs.img,format=raw,if=none -device virtio-blk-device,drive=rootfs"

_lo_qemuargs_nic1_hostfwd1="hostfwd=tcp:127.0.0.1:${QEMU_SSH_PORT:-2222}-:22"
_lo_qemuargs_nic1="-netdev type=user,id=my-shrd-net${_lo_qemuargs_nic1_hostfwd1:+,$_lo_qemuargs_nic1_hostfwd1} -device virtio-net-device,netdev=my-shrd-net"
_lo_qemuargs_usb1="-device qemu-xhci,id=xhci"

_lo_qemuargs_graphic="-display ${QEMU_DISPLAY:-gtk} -device virtio-gpu-device -serial mon:stdio"
_lo_qemuargs_graphic="${_lo_qemuargs_graphic} -global virtio-mmio.force-legacy=false"


_lo_qemuargs_aic8800d80=
# a69c:5721 aicsemi Aic MSC
_lo_qemuargs_aic8800d80="${_lo_qemuargs_aic8800d80} -device usb-host,vendorid=0xa69c,productid=0x5721"
# a69c:8d80 aicsemi AIC Wlan
_lo_qemuargs_aic8800d80="${_lo_qemuargs_aic8800d80} -device usb-host,vendorid=0xa69c,productid=0x8d80"
# 368b:8d81 AICSemi AIC 8800D80
_lo_qemuargs_aic8800d80="${_lo_qemuargs_aic8800d80} -device usb-host,vendorid=0x368b,productid=0x8d81"

# 0a12:0001 Cambridge Silicon Radio, Ltd Bluetooth Dongle (HCI mode)
_lo_qemuargs_usbbt1=
_lo_qemuargs_usbbt1="${_lo_qemuargs_usbbt1} -device usb-host,bus=xhci.0,vendorid=0x0a12,productid=0x0001"

cmd_qemu_base1="qemu-system-aarch64"
cmd_qemu_base1="${cmd_qemu_base1} -cpu cortex-a57 -m ${QEMU_MEMORY:-512M} -smp ${QEMU_CPUS:-2}"
cmd_qemu_base1="${cmd_qemu_base1} -machine virt,virtualization=on,secure=off"
# cmd_qemu_base1="${cmd_qemu_base1} -nographic"

cmd_qemu_bootroot1="${cmd_qemu_base1} ${_lo_qemuargs_bootdisk} ${_lo_qemuargs_rootdisk}"
cmd_qemu_bootroot2="${cmd_qemu_bootroot1} ${_lo_qemuargs_nic1}"

run_qemu() {
  _lo_cmd_qemu="${cmd_qemu_base1}"
  cmd_run eval "${_lo_cmd_qemu}" "$@"
}

query_nic_model() {
  run_qemu -net nic,model=?  
}

start_uboot() {

# memo to start kernel after uboot
# ./builder/run_qemu.sh start_uboot -- -nographic
# 
# virtio scan
# virtio part
# fatls virtio 1 /
# fatload virtio 1 ${kernel_addr_r} Image
# setenv bootargs console=ttyAMA0 root=/dev/vda rw rootwait
# booti ${kernel_addr_r} - ${fdtcontroladdr}

  _lo_cmd_qemu="${cmd_qemu_bootroot2}"
  _lo_dtb="${_pri_destdir}/boot/qemuarm64.dtb"
  _lo_ub="${_pri_destdir}/boot/u-boot.bin"
  
  # device_add usb-host,vendorid=0xa69c,productid=0x8d80
  _lo_qemuargs="${_lo_qemuargs} ${_lo_qemuargs_usb1} ${_lo_qemuargs_aic8800d80}"
  _lo_qemuargs="${_lo_qemuargs} ${_lo_qemuargs_usbbt1}"
  if [ -n "$NOGRAPHIC" ]; then
    _lo_qemuargs="${_lo_qemuargs} -nographic"
  else
    _lo_qemuargs="${_lo_qemuargs} ${_lo_qemuargs_graphic}"
  fi

  if [ ! -f "${_lo_dtb}" ]; then
    # shellcheck disable=SC2086
    cmd_run ${_lo_cmd_qemu} -M virt,dumpdtb=${_lo_dtb}
    cmd_run dtc -I dtb -O dts ${_lo_dtb} -o ${_lo_dtb%.dtb}.dts
  fi

  # shellcheck disable=SC2086
  cmd_run ${_lo_cmd_qemu} \
    -bios ${_lo_ub} \
    ${_lo_qemuargs} \
    "$@"
}

# Direct boot omits the FAT boot drive: the root disk is unambiguously /dev/vda.
# DISPLAY is the host X11 variable; use QEMU_DISPLAY to select the QEMU backend.
start_kernel() {
  local display=${QEMU_DISPLAY:-gtk}
  local -a args=(
    -cpu cortex-a57 -m "${QEMU_MEMORY:-2048M}" -smp "${QEMU_CPUS:-2}"
    -machine virt,virtualization=on,secure=off
    -drive "id=rootfs,file=${_pri_destdir}/rootfs.img,format=raw,if=none"
    -device virtio-blk-device,drive=rootfs
    -netdev "user,id=my-shrd-net,${_lo_qemuargs_nic1_hostfwd1}"
    -device virtio-net-device,netdev=my-shrd-net
  )
  if [[ "$display" == none ]]; then
    args+=(-nographic)
  else
    args+=(-display "$display" -device virtio-gpu-device -serial mon:stdio)
  fi
  args+=(-kernel "${_pri_destdir}/boot/Image"
    -append "console=ttyAMA0 root=/dev/vda rw rootwait init=/sbin/init ${QEMU_BOOTARGS:-}")
  cmd_run "${QEMU_BIN:-qemu-system-aarch64}" "${args[@]}" "$@"
}

show_help() {
  _lo_cmd_qemu="${cmd_qemu_base1}"

  cat <<-EOHELP
USAGE
  ${1:-$(basename $0)} [OPTIONS] [COMMAND [-- COMMAND_OPTIONS]]

OPTIONS
  --help   Show this help

ENVIRONMENT (start_kernel)
  QEMU_DISPLAY=gtk|none|...  Display backend; none for serial-only Mesa tests
  QEMU_MEMORY=2048M QEMU_CPUS=2 QEMU_SSH_PORT=2222
  QEMU_DESTDIR=destdir/qemuarm64 QEMU_BOOTARGS="..."
  Host NFS is reachable at 10.0.2.2 with the user network backend.
  See package/tester_gl2/README.md for host exports and guest commands.

COMMAND
  run_qemu      - Run qemu
  start_uboot   - Start guest with uboot image (default)
  start_kernel  - Start guest with kernel image and rootfs
  query_nic_model
    - Query the support NIC model

COMMAND_OPTIONS
  Refer to qemu help, following is hint.

  --nographic

start_uboot

  ${cmd_qemu_bootroot2} -bios ${_pri_destdir}/boot/u-boot.bin -nographic

run_qemu

  $_lo_cmd_qemu

EOHELP
}

_pri_opts="$(getopt -l "help" -- h "$@")" || exit 1

eval set -- "$_pri_opts"
while [ -n "$1" ]; do
  case "$1" in
  -h|--help)
    shift
    show_help
    exit 0
    ;;
  --)
    shift
    break
    ;;
  esac
done

log_d "Escape sequence: ctrl-a x"
log_d "Run command: $*"

command=${1:-start_uboot}
[[ $# -eq 0 ]] || shift
[[ ${1:-} != -- ]] || shift
case "$command" in
  run_qemu|start_uboot|start_kernel|query_nic_model) "$command" "$@"; exit $? ;;
  *) log_e "Unknown command: $command"; show_help; exit 2 ;;
esac
