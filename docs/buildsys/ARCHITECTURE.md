# Architecture

## Entry point and configuration

Use a fresh standalone entry point. GNU Make schedules work and shares its jobserver with recursive Make builds. Use scripts for structured metadata, archives and complex operations such as stripping a staged runtime root. Give each script explicit inputs and propagate failures.

Keep `APP_PLATFORM` and `APP_ATTR`. There is no default target platform. An omitted `APP_PLATFORM` delegates to the recipe’s upstream command, for example Make in the package source directory. Explicit `ub20` selects a managed native Linux host product and may use installed host libraries. Cross builds select `qemuarm64` or `bp` explicitly. Managed packaging and image goals require an explicit target. A trusted `site.mk` may deliberately redirect sources, workspaces and destinations. Resolve settings in command-line, site configuration, then recipe or platform-default order. Report effective values and where they came from. Keep SDK probes on check and build paths so help and config work without an SDK.

Select a named toolchain for the primary product context. Keep native tools in a separate host context. Reserve a role component in context identity and use `primary` for all initial product builds. See [roles and instances](ROLES-AND-INSTANCES.md) for extending this model.

## Build lifecycle

1. Resolve source inputs, the toolchain and declared dependencies.
2. Install the build dependency closure into a consumer-specific `BUILD_SYSROOT`. Keep the SDK sysroot as the compiler baseline and restrict target header, library and pkg-config discovery to the selected roots.
3. Configure and build in a private workspace. Use a private source copy for generators or in-tree builds that write to source.
4. Install into a fresh private `DESTDIR`, inventory and split the files, then publish binary IPKs in a local feed snapshot.
5. Install selected runtime packages into a separate root. Apply `project.json` policy and validate the result before publishing an image.

## State and ownership

Use a dedicated output directory, initially `build-v2/`. Separate mutable package work by platform, role, toolchain compatibility and source package. `APP_BUILD` is retired for new outputs. Each recipe assigns its source and build directories, optionally deriving them from shared roots such as `PKGDIR`, `PKGDIR2`, `BUILDDIR` and `BUILDDIR2`. Managed builds isolate their mutable workspaces even when site settings redirect them. Package-native builds follow upstream workspace behavior.

Base reuse on source, patch and recipe contents, effective flags and configuration, SDK and toolchain identity, and dependency archive digests. Publish success markers after the associated work succeeds. Serialize writers to each mutable workspace, root and feed. Consumers pin a complete generation for the operation. Discard or rebuild incomplete state on retry. Scope cleanup to the selected new-builder outputs.
