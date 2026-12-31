# buildsys2

Edit the [CONFIG dictionary](../buildsys2.py) at the checkout root. Python
reads that dictionary, resolves dependencies, runs the component tools, packages
their installs, assembles a runtime tree and creates a checked ext4 filesystem.
It does not read Makefile_legacy, site.mk or the earlier builder's buildsys.json.
GNU Make is still used by components with their own Makefiles.

## Try the sample

Run from the checkout root with Python 3.12+, GNU Make, binutils, a C compiler,
the sibling sources, and e2fsprogs with tar input support for mke2fs
(tested with 1.47.2). The AArch64 profiles expect the SDK in tool/gcc-aarch64.
D-Bus additionally needs Meson, Ninja and pkg-config.

```sh
python3 buildsys2.py config
python3 -m buildsys2 list
python3 -m buildsys2 --plan dist
python3 -m buildsys2 -j8 dist
python3 -m buildsys2 --from-ipks image
python3 -m buildsys2 APP_PLATFORM=ub20 -j8 dist
```

The default qemuarm64 demo includes BusyBox, Hello and Zlib. Its serial console
starts an unauthenticated shell for development. Use it only in an isolated
test environment. The output is an ext4 root filesystem. Supply a kernel
separately. The bp profile selects an AArch64 toolchain and does not provision
board firmware, partition tables or a bootloader.

## Change the configuration

Copy buildsys2.py to a trusted Python file and pass `--config myboard.py`.
A JSON file containing the dictionary itself also works. Python configurations
execute as code. Paths accept `{PROJDIR}` (checkout root), `{CONFIGDIR}`
(configuration directory), `{APP_PLATFORM}` and previously resolved path keys.
Use `KEY=value` on the command line to override a path, APP_PLATFORM,
CROSS_COMPILE, name_DIR or name_BUILDDIR for a single invocation.

| Key | Purpose |
| --- | --- |
| platforms | Compiler prefix, target architecture and optional library directory links |
| host_tools | Map of utility names to commands or absolute paths. Add meson to select a specific executable. |
| host_packages | Components compiled natively before target work. Their bin and usr/bin directories enter PATH. |
| packages | Available recipes, source locations, versions and dependencies |
| target_packages | Top-level runtime selection. An available package enters the image only when selected or required. |
| prebuilt | Target-relative destination mapped to an input file or directory tree |
| files, directories | Generated text files and empty directories |
| required | Paths that must exist before replacing the previous rootfs |
| copy_runtime_libraries | Resolve ELF interpreters and shared library dependencies with readelf and the selected compiler |
| IMAGE, image_size_mib | Filesystem output path and capacity in MiB |

For example, append the following after the dictionary in your configuration
to build a native tool and include D-Bus with its runtime dependency Expat.

```python
CONFIG["host_packages"] = ["hello"]
CONFIG["target_packages"].append("dbus")
CONFIG["required"].append("bin/dbus-daemon")
```

Register a local component whose Makefile supports the default build goal and
`make DESTDIR=... install` with

```python
CONFIG["packages"]["sensor"] = {
    "source": "{PKGDIR}/sensor",
    "version": "1.0",
    "recipe": "make",
    "depends": ["zlib"],
    "build_deps": ["expat"],
}
CONFIG["target_packages"].append("sensor")
```

Both dependencies are staged before sensor is configured. Only Zlib is included
in the runtime dependency list. The Make adapter copies the source directory
into its workspace. The optional make_args list and env dictionary customize
commands. Add a callable to RECIPES in [recipes.py](recipes.py) for a different
build system. Versions and releases are maintained in the configuration.

## Stages and outputs

```text
buildsys2-out/python/qemuarm64/    BUILDDIR
  host-work/                      native tool build directories
  host/                           native tool installation
  work/<package>/                 BUILDDIR2
  ipks/                           IPK_DIR, archives and JSON inventories
  staging/                        BUILD_SYSROOT, runtime and development files
  rootfs/                         DESTDIR, runtime files and overlays
  images/rootfs.ext4              IMAGE
```

| Request | Last stage |
| --- | --- |
| name@configure or name_defconfig | Configure after staging dependencies |
| name or name@build | Compile |
| name_ipk or ipk | Create IPKs for one package or the configured set |
| name@stage or stage | Install runtime and development IPKs into staging |
| name@install or name_install | Install the named runtime IPK into DESTDIR |
| rootfs | Assemble and validate the configured runtime tree |
| image or dist | Assemble the tree, create ext4 and run e2fsck |
| --from-ipks rootfs or --from-ipks image | Reuse current runtime archives without recompilation |

The wrapper `make -f Makefile_buildsys2 JOBS=8 dist` calls Python once.
Use `PLAN=1` to see the plan through the wrapper. The old suffixes _destpkg,
_destpkg_install and _destdep_install are compatibility aliases for IPK
creation or installation. There is no tar.xz intermediate or implicit fallback
to legacy recipes.

[plan.py](plan.py) orders the graph. [engine.py](engine.py) runs it sequentially
with parallelism inside each build. Each normal invocation refreshes the host
and staging directories and rebuilds selected workspaces. Use a separate
BUILDDIR for independent builds. Use a dedicated DESTDIR for a one-off install,
for example `python3 -m buildsys2 hello_install DESTDIR=/tmp/hello-test`.
Full assembly refuses to replace a nonempty unmanaged directory.

[ipk.py](ipk.py) reuses the first builder's Python archive and inventory helpers.
The runtime and optional -dev packages have SHA-256 sidecars with per-file
inventory. Both staging and assembly read the actual archive data; no opkg
installation or package scripts are involved. Keep sidecars with their IPKs.
Use trusted build inputs. The checksums detect changes and are not signatures.
The split recognizes common development paths, static archives and linker
symlinks. [image.py](image.py) adds runtime libraries and rejects conflicting
files, broken links and missing required paths. Libraries loaded dynamically
by application code may need explicit packages or prebuilt entries.

## Boot the sample

Use a copy so QEMU can write to the disk without changing the published image.
This example uses an existing kernel with virtio-mmio, virtio block, devtmpfs
automount and ext4 built in. Press Enter at the console prompt.

```sh
cp --sparse=always buildsys2-out/python/qemuarm64/images/rootfs.ext4 /tmp/algae-demo.ext4
qemu-system-aarch64 -M virt -cpu cortex-a57 -m 512 -nographic -monitor none -nic none \
  -kernel ../build/linux-qemuarm64/arch/arm64/boot/Image \
  -append 'console=ttyAMA0 root=/dev/vda rw rootwait loglevel=4' \
  -drive file=/tmp/algae-demo.ext4,if=none,format=raw,id=root \
  -device virtio-blk-device,drive=root
```

Inside the guest, run `uname -m`, `/usr/bin/hello` and `poweroff -f`.
Run automated tests on the host with `python3 -m unittest discover -s buildsys2/tests -v`.
