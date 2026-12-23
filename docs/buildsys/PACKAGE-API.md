# Package contract

Group each recipe by metadata, source, configure, build, private install and outputs. Start with the smallest declarations needed by the selected workflow.

| Declaration | Meaning |
| --- | --- |
| Source directory | Read-only input, for example `expat_DIR ?= $(PKGDIR2)/libexpat/expat`. A local package may use `PKGDIR`. |
| Upstream command | Preserve upstream defaults when the platform is omitted. Declare the out-of-tree command or select the [private source copy](ARCHITECTURE.md#preserve-upstream-sources) strategy before any source-writing step. |
| Workspace | Assign a writable directory under `BUILDDIR` or `BUILDDIR2` for each package. Use the [workspace layout](ARCHITECTURE.md#generated-layout) for upstream requests and managed instances. Place out-of-tree objects in `build/` and any required source copy in `src/`. |
| Managed actions | Identify revision, patches, supported roles, settings and configure, compile and install steps. |
| Dependencies | Declare host tools, target development inputs, runtime dependencies and named artifact imports separately. |
| Outputs | Identify binary package names, versions, releases, file ownership and exported artifacts. |

Expose source and work directories as package-level `?=` defaults derived from [site-configurable roots](ARCHITECTURE.md#local-customization-with-sitemk). Resolve dependent paths in the selected instance before generating rules. Detect incompatible writers resolving to the same workspace. Report the conflicting instances and path.

## Install into a test directory

Use `package@install` with an explicit command-line `DESTDIR`. Reserve the final `@install` suffix for the action and parse any preceding role using the usual instance rules.

| Proposed invocation | Result |
| --- | --- |
| `make DESTDIR="$PWD/destdir-busybox" busybox@install` | Run BusyBox's upstream build and install into the specified directory. |
| `make APP_PLATFORM=bp DESTDIR="$PWD/test" busybox@install` | Install the primary bp instance into the test directory. |
| `make APP_PLATFORM=bp DESTDIR="$PWD/test" busybox@primary@install` | Explicit spelling of the same managed request. |

Build prerequisites normally. Scope the destination to the requested install action. Prevent the command-line value from propagating through recursive Make calls to dependencies, private packaging installs or other goals. Resolve relative paths against the invocation directory before changing directories. Create the destination if missing. Reject missing or empty values, the filesystem root and paths overlapping protected sources. Preserve unrelated files on repeated installs. Keep caller-owned test directories outside automatic cleanup.

With no platform, use the recipe's upstream install action. With a platform, apply the package's target installation method to that test root. Install only the requested component's selected output. Use runtime assembly when a complete dependency closure is needed. A direct upstream install may include development files.

Translate the common destination argument into each upstream interface. For example, the [existing BusyBox rule](../../Makefile) passes `CONFIG_PREFIX`. Here `INSTALL_ROOT` is the resolved destination for this action.

```make
# Conventional Make install
$(MAKE) -C "$(foo_BUILDDIR)/build" DESTDIR="$(INSTALL_ROOT)" install

# BusyBox
$(busybox_MAKE) CONFIG_PREFIX="$(INSTALL_ROOT)" install
```

## Example dependency chain

Expat can provide the runtime library and a development output containing headers, linker symlinks and pkg-config metadata. D-Bus needs the development files and matching runtime library before Meson configure. Its runtime output requires only the Expat runtime package. Make dependency staging a prerequisite of configure even when configure is requested directly.

Resolve producers before execution. Reject missing or ambiguous producers and dependency cycles with the consumer, role and dependency chain. Select [direct or IPK installation](IPK-DESIGN.md#installation-methods) independently for each destination.
