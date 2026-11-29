# Mesa software tests on qemuarm64

These C applications need no X11, Wayland, DRM device or window:

- `test_egl`: EGL surfaceless pbuffer, desktop OpenGL by default; `--gles`
  requests an ES 2 context (Mesa can return a newer compatible context).
  Clears red, green and blue and checks every pixel using `glReadPixels`.
- `test_vulkan`: Vulkan image allocation, clear, layout transitions, copy to
  host memory, queue synchronization and CPU verification of all RGBA pixels.
  This exercises transfer operations, not shader execution or presentation.

They print renderer/device names, return 0 with PASS, and return nonzero on
failure. A pass is a smoke test, not a conformance or performance result.

## Build on the host

After `builder/build_mesa3d.sh all`, from algae-bp:

```sh
make -C package/tester_gl2
```

Defaults match the build script: Mesa in `../build/mesa3d-stack-qemuarm64/root`, dependency
packages in `../build/sysroot-qemuarm64`, and GCC in `cross/aarch64-linux-gnu`.
Override `MESA_ROOT`, `TARGET_SYSROOT` and `CROSS_COMPILE` for other builds.
Binaries are in `package/tester_gl2/out`. For BeaglePlay, build with
`make -C package/tester_gl2 APP_PLATFORM=bp` and use the binaries in `out/bp`.
To build against the old unsuffixed QEMU tree, set
`MESA_ROOT="$(realpath ../build/mesa3d-stack/root)"` and pass `-B` to make.
In the guest, set `MESA3D_STACK=/media/02_dev/algae-ws/build/mesa3d-stack`
before sourcing `setenv.sh` to use those older libraries.

Optional deployment:

```sh
make -C package/tester_gl2 install DESTDIR=/path/to/guest-root
```

The Mesa overlay does not include every runtime dependency. The guest must
provide compatible glibc, libstdc++, libgcc, zlib, libdrm and their dependencies.
Use loader errors to identify missing libraries; do not substitute host x86 files.

## Start QEMU

```sh
QEMU_DISPLAY=none builder/run_qemu.sh start_kernel
```

Direct kernel boot now attaches only rootfs.img, as `/dev/vda`, and defaults to
2 GiB RAM. It keeps the serial monitor and user networking. Set `QEMU_MEMORY`,
`QEMU_CPUS`, `QEMU_SSH_PORT`, `QEMU_DESTDIR` or `QEMU_BOOTARGS` as needed.
Extra QEMU arguments go after `--`. `-snapshot` is suitable for direct boot;
changes made in the guest are then discarded on exit. Exit with Ctrl-a x.

After the guest network and sshd are up, the host can use:

```sh
ssh -p 2222 root@127.0.0.1
```

## Host NFS setup

User networking reaches host services at `10.0.2.2`. On the host, install/start
an NFS server and export the workspace. Example `/etc/exports` entry for this
host (choose the real host user's uid/gid instead of 1000 if different):

```text
/home/joelai/02_dev/algae-ws 127.0.0.1(ro,sync,no_subtree_check,all_squash,anonuid=1000,anongid=1000,insecure)
```

Apply with `sudo exportfs -ra`; inspect with `sudo exportfs -v`. QEMU's host-side
NFS connections can appear as localhost and use unprivileged ports, hence this
client address and `insecure`. Keep the shared tree readable by the mapped user.
No host exports or services are changed by the launcher.

In the guest (root), bring up its actual interface and mount:

```sh
ip link set eth0 up
udhcpc -i eth0
mkdir -p /mnt/algae-ws
mount -t nfs -o ro,nolock,vers=3,proto=tcp \
  10.0.2.2:/home/joelai/02_dev/algae-ws /mnt/algae-ws
```

If using BusyBox, prefix `mount` with `busybox` as needed. NFSv3 requires host
rpcbind/mountd and NFS services; check mountd logs for export rejections.
The guest kernel needs NFS client support. Existing `builder/devsync.sh -m`
can instead mount its configured broader host workspace exports.

## Run against the NFS Mesa tree

In the guest:

```sh
export MESADIR=/mnt/algae-ws/build/mesa3d-stack-qemuarm64/root
export LD_LIBRARY_PATH="$MESADIR/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export PATH="$MESADIR/usr/bin:$PATH"
export LIBGL_ALWAYS_SOFTWARE=true
export GALLIUM_DRIVER=llvmpipe
export EGL_PLATFORM=surfaceless

# Relocate the installed manifest's absolute /usr/lib library path.
sed "s|/usr/lib/|$MESADIR/usr/lib/|g" \
  "$MESADIR/usr/share/vulkan/icd.d/lvp_icd.aarch64.json" > /tmp/lvp-qemu.json
export VK_DRIVER_FILES=/tmp/lvp-qemu.json

cd /mnt/algae-ws/algae-bp/package/tester_gl2/out
./test_egl && ./test_egl --gles && ./test_vulkan
```

Expect llvmpipe for GL and a CPU llvmpipe/lavapipe Vulkan device, and three PASS
messages. If the manifest filename differs, inspect `usr/share/vulkan/icd.d`.
For a Mesa package installed into `/usr`, source its `/mesa-software-env.sh`
instead of relocating the staged libraries and manifest. `eglinfo` and
`vulkaninfo --summary` provide extra diagnostic enumeration.

## Optional graphical QEMU window

```sh
QEMU_DISPLAY=gtk builder/run_qemu.sh start_kernel
```

This attaches `virtio-gpu-device` for a 2D display. The current
`linux-qemuarm64.config` lacks DRM/virtio-GPU support. Enable `CONFIG_DRM` and
`CONFIG_DRM_VIRTIO_GPU` (plus framebuffer console/DRM fbdev emulation for a text
console) and rebuild/deploy the guest kernel to use it. Host QEMU needs the
chosen display backend; `qemu-system-aarch64 -display help` lists available ones.

`test_egl` and `test_vulkan` are offscreen tests. For a visible sample, build
and run `test_display` (added 2026-11-29). It renders GLES color bars into a
320x240 EGL pbuffer, reads the pixels and scales/copies them into `/dev/fb0`.
The bars remain visible for 10 seconds; the original framebuffer is restored
on normal exit or Ctrl-C. Run from the serial terminal as root, without a
compositor or another application controlling the display.

Enable these in the **kernel being booted**, then rebuild/deploy and restart:

```ini
CONFIG_VIRTIO_MENU=y
CONFIG_VIRTIO_MMIO=y
CONFIG_DRM=y
CONFIG_DRM_VIRTIO_GPU=y
CONFIG_DRM_VIRTIO_GPU_KMS=y
CONFIG_DRM_FBDEV_EMULATION=y
```

For a text console in the window also enable `CONFIG_VT=y`,
`CONFIG_VT_CONSOLE=y` and `CONFIG_FRAMEBUFFER_CONSOLE=y`. Kconfig selects the
DRM helper dependencies. The checked-in config still needs these GPU options;
this sample does not change or rebuild your kernel automatically.

Host:

```sh
make -C package/tester_gl2
QEMU_DISPLAY=gtk builder/run_qemu.sh start_kernel
```

Guest, after mounting the workspace:

```sh
dmesg | grep -Ei 'virtio_gpu|drm|fbcon'
ls -l /dev/dri /dev/fb0
cd /media/02_dev/algae-ws/algae-bp/package/tester_gl2
export LD_LIBRARY_PATH=/media/02_dev/algae-ws/build/mesa3d-stack-qemuarm64/root/usr/lib
export LIBGL_ALWAYS_SOFTWARE=true
export GALLIUM_DRIVER=llvmpipe
./out/test_display
```

If `/dev/fb0` is absent, fix guest kernel/driver initialization first. If devices
are not populated automatically, mount devtmpfs on `/dev` as part of guest init.
“Display output is not active” means no guest scanout is active; adding a QEMU
GPU device alone does not initialize it. DRM fbdev emulation normally selects
a mode when the guest driver starts.

This sample uses CPU rendering and framebuffer presentation. The Mesa build
uses `-Dplatforms=[]`; direct window-system EGL presentation needs another Mesa
configuration and a compositor/display server. Host GPU acceleration via
virgl/Venus requires a separate guest/host configuration.

References: [QEMU user networking](https://www.qemu.org/docs/master/system/devices/net.html),
[QEMU virtio GPU](https://www.qemu.org/docs/master/system/devices/virtio/virtio-gpu.html),
[Mesa llvmpipe](https://docs.mesa3d.org/drivers/llvmpipe.html).

## Validation (2026-11-28)

Both programs cross-compiled as AArch64 with `-Wall -Wextra -Werror`.
All three invocations passed under `qemu-aarch64` using the staged Mesa
26.3.0-devel / LLVM 24 libraries (desktop GL 4.6, GLES 3.2, Vulkan llvmpipe).
Native host runs also passed. The revised full-system launcher, with
`QEMU_DISPLAY=none` and `-snapshot`, mounted `/dev/vda`, reached the login prompt,
and obtained `10.0.2.15` via DHCP. Host NFS mounting, graphical display and these
applications inside the full-system guest have not yet been verified.
