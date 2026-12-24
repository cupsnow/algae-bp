# Algae buildsys

Run from the checkout root. The production Makefile remains available separately.
GNU Make and Python 3 drive the build. The example needs GCC, install and ar.

## Try the local component

```sh
make -f Makefile.buildsys list
make -f Makefile.buildsys APP_PLATFORM=ub20 config
make -f Makefile.buildsys APP_PLATFORM= hello
make -f Makefile.buildsys APP_PLATFORM=ub20 hello@install DESTDIR="$PWD/destdir-hello"
./destdir-hello/usr/bin/hello
make -f Makefile.buildsys APP_PLATFORM=ub20 dist
./build-v2/output/ub20/current/rootfs/usr/bin/hello
```

The last two commands use [project.json](../project.json). The example prints
`Hello from Algae!`. A plain package build needs no project file.

## Add a package

For a local Make component named `sensor`, put the sources and Makefile in
`package/sensor/`. Copy [hello's Makefile](../package/hello/Makefile) as a
starting point. Use `$(CC)` and honor `$(DESTDIR)` during installation.

Create `buildsys/packages/sensor/sensor.mk` with one line.

```make
packages += sensor
```

Run `make -f Makefile.buildsys list` and then `make -f Makefile.buildsys sensor`.
Make discovers every `buildsys/packages/*/*.mk` at startup. Use a unique
lowercase name with letters, digits and hyphens. Leave `help`, `config`, `list`
and `dist` for the entry point. No central package list or Python edit is needed.

For a sibling CMake component that uses Expat, the complete recipe could be

```make
packages += sensor
sensor_DIR ?= $(PKGDIR2)/sensor
sensor_CLASS ?= cmake
sensor_DEPS ?= expat
sensor_CONFIGURE_ARGS ?= $(if $(APP_PLATFORM),-DBUILD_TESTING=OFF)
```

Build it with `make -f Makefile.buildsys -j4 APP_PLATFORM=qemuarm64 sensor`.
See [D-Bus](packages/dbus/dbus.mk) and [Expat](packages/expat/expat.mk) for
working examples. Managed dependencies install into private directories, then
Make stages their full installs into the consumer's `BUILD_SYSROOT` before
configuration. Declare each direct development input. An upstream request
leaves discovery to the component. Test installs copy only the selected component.

### Recipe reference

Prefix fields with the package name and an underscore. Use recursive `?=`
defaults so site and command-line overrides can redirect paths.

| Field | Default or behavior |
| --- | --- |
| DIR | `$(PKGDIR)/name` for local code. Use `$(PKGDIR2)/name` for a sibling. |
| BUILDDIR | `$(work)/name`. Give each writer its own directory. |
| CLASS | `make` copies sources into private `src/`. `kconfig` also runs oldconfig or defconfig. `configure` and `cmake` use out-of-tree `build/`. |
| CONFIG | Optional Kconfig file. See [BusyBox](packages/busybox/busybox.mk). |
| CONFIGURE_ARGS | Arguments to configure or CMake. Supply any required cross configure options in the recipe. |
| MAKE_ARGS | Arguments shared by build and install. |
| BUILD_TARGET | Empty selects the upstream default goal. |
| INSTALL_TARGET | Defaults to `install`. |
| INSTALL_VAR | Defaults to `DESTDIR`. BusyBox uses `CONFIG_PREFIX`. |
| DEPS | Space-separated managed build dependencies. |

Argument lists use shell-style quoting and execute without shell expansion.
The Make class copies the component directory only. A component that includes
files outside its source directory may need explicit absolute paths or an adapter.

## Layout

```text
Makefile.buildsys                public entry
project.json                     example publication selection
package/hello/                   local component
buildsys/
  main.mk                        site, roots and selection
  core/                          recipe defaults, graph, paths and compiler environment
  platforms/                     product attributes and primary toolchain
  toolchains/                    native and AArch64 prefixes
  packages/<name>/<name>.mk      component recipe
  classes/actions.py             configure, build and install actions
  run.py                         one package execution
  packaging/ipk.py               archives and package.json inventories
  images/rootfs.py               overlay assembly and required path checks
  scripts/project.py             project selection and publication
  tests/check.sh                 isolated regression tests
```

Set `APP_PLATFORM ?= qemuarm64` in `site.mk` to select a default platform.
With `?=`, the command line takes precedence over the environment, followed by
the site default. An unset or empty effective value selects upstream mode.
Use `make -f Makefile.buildsys APP_PLATFORM= hello` to bypass a site default. Managed choices are `ub20` (native),
`qemuarm64` and `bp` (AArch64). The primary role accepts either `name` or
`name@primary`. Use `site.mk` for local settings such as
`AARCH64_TOOLCHAIN_PATH`, `CROSS_COMPILE`, `APP_ATTR` or package paths.

```text
../build-v2/                     BUILDDIR2
  upstream/<name>/
  <platform>/primary/work/<name>/
build-v2/                        BUILDDIR
  <platform>/primary/destdir/<producer>/
  <platform>/primary/staging/<consumer>/
  output/<platform>/current/     published generation under OUTPUT_DIR
    packages/primary/*.ipk
    packages/primary/<name>/package.json
    rootfs/                      optional overlay
```

## Publish a project

Set `PROJECT_FILE=path/to/project.json` for a different project. Add the new
package under `packages` with a version and optional release (default 1).
The optional `depends` list records runtime package names. Include them in
the project explicitly. Omit `rootfs` for IPKs only. Required paths are
relative to the overlay. Inspect a package using

```sh
ar p build-v2/output/ub20/current/packages/primary/hello_*.ipk data.tar.gz | tar -tzf -
```

Publication switches `current` after successful validation. Old generations
remain on disk. Each IPK currently contains the entire install, including any
development files. The overlay needs a base OS and runtime libraries to boot.
There is no automatic runtime closure, ABI variant, MCU, Meson or incremental
cache support yet. Builds recreate owned work subdirectories. Avoid concurrent
independent Make invocations sharing staging or publication paths.

Run `bash buildsys/tests/check.sh` for isolated tests. To exercise the real
dependency chain, use `make -f Makefile.buildsys -j4 APP_PLATFORM=ub20 dbus`
with sibling libexpat and dbus checkouts and CMake installed.
