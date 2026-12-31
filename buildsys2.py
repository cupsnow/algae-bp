"""Edit CONFIG here, or copy this file and select it with --config FILE."""
CONFIG = {
    "APP_PLATFORM": "qemuarm64",
    "platforms": {
        "qemuarm64": {"arch": "aarch64", "links": {"lib64": "lib"},
                      "CROSS_COMPILE": "{PROJDIR}/tool/gcc-aarch64/bin/aarch64-linux-gnu-"},
        "bp": {"arch": "aarch64", "links": {"lib64": "lib"},
                      "CROSS_COMPILE": "{PROJDIR}/tool/gcc-aarch64/bin/aarch64-linux-gnu-"},
        "ub20": {"arch": "native", "CROSS_COMPILE": ""},
    },
    "PKGDIR": "{PROJDIR}/package",
    "PKGDIR2": "{PROJDIR}/..",
    "BUILDDIR": "{PROJDIR}/buildsys2-out/python/{APP_PLATFORM}",
    "BUILDDIR2": "{BUILDDIR}/work",
    "BUILD_SYSROOT": "{BUILDDIR}/staging",
    "IPK_DIR": "{BUILDDIR}/ipks",
    "DESTDIR": "{BUILDDIR}/rootfs",
    "IMAGE": "{BUILDDIR}/images/rootfs.ext4",
    "image_size_mib": 64,

    # System executables and optional components compiled for the build machine.
    "host_tools": {"make": "make", "ar": "ar", "readelf": "readelf",
                   "mkfs": "mke2fs", "fsck": "e2fsck"},
    "host_packages": [],

    # Only these packages and their runtime dependencies enter the image.
    "target_packages": ["busybox", "hello", "zlib"],
    "packages": {
        "hello": {"source": "{PKGDIR}/hello", "recipe": "make", "version": "1.0"},
        "zlib": {"source": "{PKGDIR2}/zlib", "recipe": "zlib", "version": "1.3.2"},
        "busybox": {"source": "{PKGDIR2}/busybox", "recipe": "busybox",
                    "version": "1.36.1", "config": "{PROJDIR}/busybox.config"},
        "expat": {"source": "{PKGDIR2}/libexpat/expat", "recipe": "expat",
                  "version": "2.9.0"},
        "dbus": {"source": "{PKGDIR2}/dbus", "recipe": "dbus",
                 "version": "1.16.99-alpha", "depends": ["expat"]},
    },
    # Keys are paths relative to the target root. Values are source files or trees.
    "prebuilt": {"etc/hosts": "{PROJDIR}/prebuilt/common/etc/hosts"},
    "directories": ["dev", "proc", "sys", "tmp", "run", "root", "var/log"],
    "files": {
        "etc/hostname": "algae\n",
        "etc/inittab": "::sysinit:/bin/mount -t proc proc /proc\n"
                       "::sysinit:/bin/mount -t sysfs sysfs /sys\n"
                       "::sysinit:/usr/bin/hello\n"
                       "::askfirst:-/bin/sh\n"
                       "::shutdown:/bin/umount -a -r\n",
    },
    "copy_runtime_libraries": True,
    "required": ["sbin/init", "bin/sh", "usr/bin/hello", "etc/hosts", "lib/libz.so.1"],
}

if __name__ == "__main__":
    from buildsys2.__main__ import main
    main()
