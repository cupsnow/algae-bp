# Build system architecture

## Proposed source layout

Keep shared rules in `buildsys/` and upstream components in their existing locations. The production Makefile remains the migration reference. The new entry point will load `buildsys/main.mk`. Its public filename is still open.

```text
$(PROJDIR)/
    Makefile                  # production entry during migration
    site.mk                   # optional local settings
    project.json              # project inputs and distribution policy
    buildsys/
        main.mk
        core/                 # configuration, dispatch, instances and scheduling
        classes/              # reusable Make, Autotools, CMake and Meson actions
        platforms/            # product attributes, roles and toolchain mappings
            ub20.mk
            qemuarm64.mk
            bp.mk
        toolchains/           # named compiler, SDK and binary tool definitions
        packages/             # recipes and package-specific patches
            expat/expat.mk
            dbus/dbus.mk
            zlib/zlib.mk
        packaging/            # file ownership, inventories and IPK creation
        images/               # root filesystem and image assembly
        scripts/              # helpers for complex operations such as stripping
        tests/                # isolated fixtures and integration checks
```

Register package definitions before resolving their dependencies. A platform maps roles to named toolchains. A recipe selects build actions and declares supported roles. The project selects final deliverables through `project.json`. The [distribution rules](IPK-DESIGN.md) use that selection to schedule packaging and image assembly.

## Generated layout

The following tree shows the default relationship between workspaces and published artifacts. Each package directory under `work/` or `upstream/` has the same internal layout.

```text
$(BUILDDIR)/
    host/<host-id>/           # native build tools and their dependencies
    upstream/<package>/       # no platform selected
    <platform>/<role-dir>/
        work/<package>/
            build/            # out-of-tree configuration and objects
            src/              # private copy only when source writes are needed
        destdir/<package>/    # private install before splitting
        staging/<consumer>/   # consumer-specific BUILD_SYSROOT
        manifests/            # inputs, file ownership and dependency records
        logs/                 # package and stage logs

$(OUTPUT_DIR)/<platform>/
    packages/<role-dir>/    # published IPKs and inventories
    rootfs/                   # validated runtime trees
    images/                   # final images and checksums
```

Use the [role directory name](ROLES-AND-INSTANCES.md#role-directory-names) for both workspaces and published packages. A single-ABI role uses `primary` or `mcu`. A role with concurrent ABI variants uses separate names such as `primary-aarch64` and `primary-armhf`.

The host ID covers host compatibility and tool inputs. An explicit `ub20` product uses the managed platform tree. Keep separate project selections and published generations isolated within each output category. Only publish requested deliverables. A package-only delivery finishes under `packages/`.

By default `BUILDDIR2` follows `BUILDDIR`. Redirecting it moves upstream workspaces and managed `work/` directories for recipes using that root. Private installs, staging, manifests and logs stay under `BUILDDIR`. Use `OUTPUT_DIR` to relocate publication independently.

## Resolve the request before loading platform settings

1. Capture the caller's `APP_PLATFORM` from the command line or environment, with the command line taking precedence. Treat an empty value as omitted. Reserve this selection before reading trusted `site.mk` so a legacy site default cannot silently enable a platform.
2. Resolve package paths and settings from explicit overrides, site settings and recipe defaults, in that order. A site may select a different source tree or redirect intermediate and final outputs. Report effective values and origins, including `APP_ATTR`.
3. For an unqualified package with no platform, run its upstream build in the package workspace. Preserve upstream defaults, the Make jobserver and the command's exit status. Skip managed staging, compiler selection and packaging.
4. For an explicit platform, validate the requested [instances](ROLES-AND-INSTANCES.md). Reject unknown platforms, absent roles and unsupported combinations before building. Require a platform for qualified requests and managed distribution. Keep informational goals usable without an SDK.

## Local customization with site.mk

Expose tunable build-system and package variables through GNU Make `?=` defaults. Load the optional, untracked `site.mk` once after establishing the project root and caller's platform selection, before applying defaults or calculating dependent paths. A developer can then change machine-specific settings without editing shared recipes.

For example, the proposed shared definitions for an AArch64 product could read as follows. The instance resolver supplies `ROLE` and an optional `ABI_VARIANT` for each managed build.

```make
-include $(PROJDIR)/site.mk

PKGDIR ?= $(PROJDIR)/package
PKGDIR2 ?= $(abspath $(PROJDIR)/..)
BUILDDIR ?= $(PROJDIR)/build-v2
BUILDDIR2 ?= $(BUILDDIR)
OUTPUT_DIR ?= $(BUILDDIR)/output
AARCH64_TOOLCHAIN_PATH ?= $(PROJDIR)/tool/gcc-aarch64
CROSS_COMPILE ?= $(AARCH64_TOOLCHAIN_PATH)/bin/aarch64-linux-gnu-

expat_DIR ?= $(PKGDIR2)/libexpat/expat
ifeq ($(strip $(APP_PLATFORM)),)
expat_BUILDDIR ?= $(BUILDDIR2)/upstream/expat
else
ROLE_DIRNAME = $(ROLE)$(if $(ABI_VARIANT),-$(ABI_VARIANT))
expat_BUILDDIR ?= $(BUILDDIR2)/$(APP_PLATFORM)/$(ROLE_DIRNAME)/work/expat
endif
```

A developer could put these settings in `site.mk`.

```make
BUILDDIR2 := /scratch/algae
expat_DIR := $(HOME)/src/libexpat/expat
AARCH64_TOOLCHAIN_PATH := /opt/sdk/aarch64
OUTPUT_DIR := $(HOME)/artifacts/algae
```

With these settings, an upstream request uses `/scratch/algae/upstream/expat`. A managed qemuarm64 build uses `/scratch/algae/qemuarm64/primary/work/expat`. The compiler prefix follows the new SDK directory. A command-line assignment such as `expat_DIR=/tmp/expat` takes precedence for that invocation. Use recursive `=` in the site file for expressions that depend on defaults defined later. Use `:=` when all referenced values are already available.

GNU Make applies `?=` only to undefined variables. An imported environment value or an explicitly empty assignment counts as defined. Ordinary site assignments take precedence over imported environment values under normal Make invocation. Validate required paths before use and diagnose empty values by variable name. Keep `APP_PLATFORM` subject to the caller-selection rule above.

## Preserve upstream sources

Treat the selected component source directory as read-only for every build, including requests with no platform. Give those requests a separate package workspace, for example `$(BUILDDIR2)/upstream/expat`. Managed builds use the instance workspace shown above.

1. **Build out of tree by default.** Point the upstream build system at the original sources and direct configuration, generated files and objects to the workspace.
2. **Copy when source writes are required.** If any step needs to modify sources, first copy the component into a private directory under its workspace. Run patches, bootstrap tools and in-tree builds there. For a Make-only component this can be as simple as `$(MAKE) -C "$(foo_BUILDDIR)/src"` after copying.

Declare the strategy in the recipe before running any commands. A failed compile alone is insufficient evidence that an upstream project requires an in-tree build. Refresh the copy from a clean directory when inputs change so deleted files disappear. Reject overlapping source and work paths after resolving site overrides and symlinks. Avoid writable links back into the original tree. Cleanup removes only builder-owned workspace files.

## Managed builds

`ub20` targets the Linux machine running the build, often Ubuntu. Use its native toolchain and allow host library discovery. Record the host, compiler and resolved system dependencies where available. The name alone provides no Ubuntu release or ABI guarantee.

Cross builds select a named toolchain for each role. Use the SDK sysroot as the compiler baseline and a consumer-specific `BUILD_SYSROOT` for declared development inputs. Restrict target headers, libraries and pkg-config discovery to those roots. Run build-time generators in a separate host context.

GNU Make schedules declared dependencies and passes the jobserver to recursive Make builds. Group actions by package and stage. Use a fresh private install for IPK creation. For direct installs, pass the resolved destination to the component. A [test installation](PACKAGE-API.md#install-into-a-test-directory) accepts a command-line `DESTDIR` scoped to that action. Scripts can handle complex jobs such as generating inventories or stripping an assembled runtime tree.

## Reuse and recovery

Record the effective ABI in every managed build fingerprint. If it changes under the same role directory, invalidate incompatible objects, staging roots and dependent outputs before reuse. Include effective paths, source and patch contents, recipe, flags, SDK identity and dependency digests in freshness checks. An input change invalidates the affected stage and its consumers. Serialize writers to each mutable path. Publish complete generations after validation and keep the previous successful generation usable after interruption. Limit cleanup to owned outputs, including redirected paths.
