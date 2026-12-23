# Existing builder

The [root Makefile](../../Makefile) is the production reference. These observations come from source inspection.

| Area | Current behavior |
| --- | --- |
| Selection | Includes [builder/proj.mk](../../builder/proj.mk) and optional `site.mk`. The Makefile falls back to `bp`. The local [site configuration](../../builder/site-qemuarm64.mk) supplies `qemuarm64` first. |
| Paths | `PKGDIR` and `PKGDIR2` locate local and sibling sources. Recipes such as Expat assign `expat_DIR` and `expat_BUILDDIR`. Both bp and qemuarm64 map to `APP_BUILD=aarch64`, so CPU-only work paths can collide. |
| Development files | `DEF_DESTDEP` packages a private installation into a tar archive and provides extraction rules. Existing files in a shared root can influence later builds. |
| Final distribution | `dist` invokes `dist-$(APP_PLATFORM)`. Both `dist-bp` and `dist-qemuarm64` run platform steps including root filesystem image generation. |
| IPK trial | `ipk` invokes `dbus_ipk`, which depends on `expat_ipk`. [build-ipk.py](../../builder/build-ipk.py) converts existing install archives to runtime IPKs. |
| opkg | Separate rules build and install the opkg program itself. The distribution and IPK creation recipes above do not use it to install packages. |

The proposed delivery workflow adds IPK selection alongside image creation. Its public goal name remains open.
