# Algae buildsys

Run from the checkout root. The current `Makefile` links to `Makefile_buildsys`.
Use `make -f Makefile_legacy` for the legacy builder. GNU Make schedules packages and runs their stages
with Bash, flock, GNU tar and coreutils. Python 3 handles path checks, project
JSON and publication. The example also needs GCC and ar.

## Try the local component

```sh
make -f Makefile_buildsys list
make -f Makefile_buildsys APP_PLATFORM=ub20 config
make -f Makefile_buildsys APP_PLATFORM= hello
make -f Makefile_buildsys APP_PLATFORM=ub20 hello@install DESTDIR="$PWD/destdir-hello"
./destdir-hello/usr/bin/hello
make -f Makefile_buildsys APP_PLATFORM=ub20 dist
../build-v2/output/ub20/current/rootfs/usr/bin/hello
```

The last two commands use [buildsys.json](../buildsys.json). The example prints
`Hello from Algae!`. A plain package build needs no project file.

## Add a package

For a local Make component named `sensor`, put the sources and Makefile in
`package/sensor/`. Copy [hello's Makefile](../package/hello/Makefile) as a
starting point. Use `$(CC)` and honor `$(DESTDIR)` during installation.

Create `buildsys/packages/sensor/sensor.mk` with the local source override.

```make
packages += sensor
sensor_DIR ?= $(PKGDIR)/sensor
```

Run `make -f Makefile_buildsys list` and then `make -f Makefile_buildsys sensor`.
Make discovers every `buildsys/packages/*/*.mk` at startup. Use a unique
lowercase name with letters, digits and hyphens. Leave `help`, `config`, `list`
and `dist` for the entry point. No central package list or Python edit is needed.

For a sibling CMake component under `$(PKGDIR2)/sensor` that uses Expat, use

```make
packages += sensor
sensor_CLASS ?= cmake
sensor_DEPS ?= expat
sensor_CONFIGURE_ARGS ?= $(if $(APP_PLATFORM),-DBUILD_TESTING=OFF)
```

Build it with `make -f Makefile_buildsys -j4 APP_PLATFORM=qemuarm64 sensor`.
See [D-Bus](packages/dbus/dbus.mk) and [Expat](packages/expat/expat.mk) for
working examples. Managed dependencies install into private directories, then
Make stages their full installs into the consumer's `BUILD_SYSROOT` before
configuration. Declare each direct development input. An upstream request
leaves discovery to the component. Test installs copy only the selected component.

### Customize individual stages

Override only the stages that differ from the selected class. For example,
this complete recipe builds a single C file directly in a private build directory.

```make
sensor_DIR ?= $(PKGDIR)/sensor

define sensor_BUILD_CMDS
    "$${CC:-cc}" "$(SOURCE_DIR)/sensor.c" -o sensor
endef

define sensor_INSTALL_CMDS
    install -Dm755 sensor "$(INSTALL_ROOT)/usr/bin/sensor"
endef

$(eval $(call generic-package,sensor))
```

Choose either a registration helper or `packages += sensor`. The helpers
`cmake-package`, `autotools-package` and `meson-package` select their named
classes. The CMake helper accepts `sensor_CMAKE_ARGS` as the default for
`sensor_CONFIGURE_ARGS`. See [Expat](packages/expat/expat.mk).

The hooks `name_CONFIGURE_CMDS`, `name_BUILD_CMDS` and `name_INSTALL_CMDS`
run in `$(BUILD_DIR)`. Use `$(SOURCE_DIR)` for read-only inputs,
`$(BUILD_SYSROOT)` for managed dependencies and `$(INSTALL_ROOT)` during
installation. Each stage inherits the managed tool environment. Write
`$$CC` for the shell compiler and `$(MAKE)` for recursive Make.
`name_PREPARE_CMDS` runs from the project root and must create the build
directory if it replaces the default preparation.

```sh
make -f Makefile_buildsys APP_PLATFORM=ub20 expat@configure
make -f Makefile_buildsys APP_PLATFORM=ub20 expat@build
make -f Makefile_buildsys APP_PLATFORM=ub20 expat@clean
make -f Makefile_buildsys APP_PLATFORM=ub20 expat@rebuild
```

`@configure` stops before compilation unless another requested goal needs the
same package built. `@build`, `@rebuild` and the bare name all start fresh.
Run `@clean` separately. It removes only the owned workspace's `src/` and
`build/`, leaving installs, staging, publications and the ownership marker.
Use `make -n` to inspect the expanded commands.

### Recipe reference

Prefix fields with the package name and an underscore. Use recursive `?=`
defaults so site and command-line overrides can redirect paths.

| Field | Default or behavior |
| --- | --- |
| DIR | `$(PKGDIR2)/name` by default. Set `$(PKGDIR)/name` for local code. |
| BUILDDIR | `$(work)/name`. Give each writer its own directory. |
| CLASS | `make` copies sources into private `src/`. `kconfig` also runs oldconfig or defconfig. `generic`, `configure`, `autotools`, `cmake` and `meson` use out-of-tree `build/`. |
| CONFIG | Optional Kconfig file. See [BusyBox](packages/busybox/busybox.mk). |
| CONFIGURE_ARGS | Arguments to configure, CMake or Meson setup. Autotools adds a managed prefix and cross host for an existing configure script. |
| MAKE_ARGS | Arguments shared by build and install. |
| BUILD_TARGET | Empty selects the upstream default goal. |
| INSTALL_TARGET | Defaults to `install`. |
| INSTALL_VAR | Defaults to `DESTDIR`. BusyBox uses `CONFIG_PREFIX`. |
| DEPS | Space-separated managed build dependencies. |

The command fields and argument lists are trusted Bash fragments after Make
expansion. Quote paths and escape shell dollars. Meson uses `MESON` (default
`.venv/bin/meson` if present) and Ninja. Its install stage uses `meson install`.
The current cross classes target AArch64 Linux.
The Make class copies the component directory only. A component that includes
files outside its source directory may need explicit absolute paths or an adapter.

## Layout

```text
Makefile_buildsys                public entry
buildsys.json                     example publication selection
package/hello/                   local component
buildsys/
  main.mk                        entry point for shared rules
  core/config.mk                 site settings and default paths
  core/packages.mk               registration and recipe defaults
  core/dispatch.mk               package goals and aliases
  core/info.mk                   help, list, config and print_%
  core/project.mk                dist selection and publication
  core/graph.mk                  dependency validation and prerequisites
  platforms/                     product attributes and primary toolchain
  toolchains/                    native and AArch64 prefixes
  packages/<name>/<name>.mk      component recipe
  classes/*.mk                   reusable Make commands for each build class
  core/rules.mk                  stage ordering, overrides and workspace lock
  packaging/ipk.py               archives and package.json inventories
  images/rootfs.py               overlay assembly and required path checks
  scripts/project.py             project selection and publication
  tests/check.sh                 isolated regression tests
```

Set `APP_PLATFORM ?= qemuarm64` in `site.mk` to select a default platform.
With `?=`, the command line takes precedence over the environment, followed by
the site default. An unset or empty effective value selects upstream mode.
Use `make -f Makefile_buildsys APP_PLATFORM= hello` to bypass a site default. Managed choices are `ub20` (native),
`qemuarm64` and `bp` (AArch64). The primary role accepts either `name` or
`name@primary`. Use `site.mk` for local settings such as
`AARCH64_TOOLCHAIN_PATH`, `CROSS_COMPILE`, `APP_ATTR` or package paths.

```text
../build-v2/                     BUILDDIR2
  work/<name>/
  <platform>/primary/work/<name>/
  output/<platform>/current/     published generation under OUTPUT_DIR
    packages/primary/*.ipk
    packages/primary/<name>/package.json
    rootfs/                      optional overlay
build-v2/                        BUILDDIR
  <platform>/primary/destdir/<producer>/
  <platform>/primary/staging/<consumer>/
```

## Follow a request

For `make APP_PLATFORM=ub20 dbus@primary@install DESTDIR=/tmp/dbus-test`,
dispatch validates the role and action, then emits the alias prerequisite
`dbus@primary@install: dbus`. The graph checks the selected dependencies
and emits `dbus: expat`. Make schedules Expat once, even when requested
explicitly in the same invocation. The D-Bus recipe stages Expat before
configuration and installs only D-Bus into the test directory.

The package recipe passes its expanded commands to one Bash process through
a private target variable. This keeps the lock across stages. Other recipes
retain GNU Make's usual shell and prerequisite expansion behavior.
Use `make -n APP_PLATFORM=ub20 dbus` to inspect the generated commands.

## Publish a project

Set `PROJECT_FILE=path/to/buildsys.json` for a different project. Add the new
package under `packages` with a version and optional release (default 1).
The optional `depends` list records runtime package names. Include them in
the project explicitly. Omit `rootfs` for IPKs only. Required paths are
relative to the overlay. Inspect a package using

```sh
ar p ../build-v2/output/ub20/current/packages/primary/hello_*.ipk data.tar.gz | tar -tzf -
```

Publication switches `current` after successful validation. Old generations
remain on disk. Each IPK currently contains the entire install, including any
development files. The overlay needs a base OS and runtime libraries to boot.
There is no automatic runtime closure, ABI variant, MCU or incremental
cache support yet. Builds recreate owned work subdirectories. Avoid concurrent
independent Make invocations sharing staging or publication paths.

Run `bash buildsys/tests/check.sh` for isolated tests. To exercise the real
dependency chain, use `make -f Makefile_buildsys -j4 APP_PLATFORM=ub20 dbus`
with sibling libexpat and dbus checkouts and CMake installed.
