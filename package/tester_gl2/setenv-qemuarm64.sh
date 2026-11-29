# Source in the guest. Set MESA3D_STACK to use an existing custom build.

ALGAEWS=${ALGAEWS:-/media/02_dev/algae-ws}
APP_PLATFORM=${APP_PLATFORM:-qemuarm64}
MESA3D_STACK=${MESA3D_STACK:-${ALGAEWS}/build/mesa3d-stack-${APP_PLATFORM}}
MESADIR=${MESA3D_STACK}/root
LD_LIBS="${MESADIR}/usr/lib"

sed "s|/usr/lib/|${MESADIR}/usr/lib/|g" \
  "${MESADIR}/usr/share/vulkan/icd.d/lvp_icd.aarch64.json" \
  > "/tmp/lvp-${APP_PLATFORM}.json" || return 1

export LD_LIBRARY_PATH="${LD_LIBS}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export VK_DRIVER_FILES="/tmp/lvp-${APP_PLATFORM}.json"

ko() {
  modprobe virtio_gpu
}

sample() {
  # LIBGL_ALWAYS_SOFTWARE=true GALLIUM_DRIVER=llvmpipe \
  #   /media/02_dev/algae-ws/algae-bp/package/tester_gl2/out/test_display
  LIBGL_ALWAYS_SOFTWARE=true GALLIUM_DRIVER=llvmpipe \
    /media/02_dev/algae-ws/algae-bp/package/tester_gl2/out/test_triangle
}
