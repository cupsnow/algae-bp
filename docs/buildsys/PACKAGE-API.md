# Package recipe contract

Start with Expat and D-Bus recipes. Group recipe declarations and actions by package and build stage. Factor out shared lifecycle operations when both recipes show what they have in common.

| Declaration | Purpose |
| --- | --- |
| Source name, source directory and patches | Identify and prepare the package source |
| Build directory | Assign the workspace, including an out-of-tree path when supported |
| Package-native command | Run the upstream build when the platform is omitted |
| Version and release | Identify published packages |
| Configure, build and install steps | Build with the resolved toolchain and install into private `DESTDIR` |
| Build dependencies | Select binary packages installed into `BUILD_SYSROOT` before configure |
| Binary outputs | Give each output a name, file assignment and runtime dependencies |

Resolve binary names to registered producers before scheduling. Report missing producers, duplicate producers and cycles. Make staging a prerequisite of configure so it holds for every entry point that reaches configure.

Expat emits `expat` and `expat-dev`. The development package depends on the matching runtime package. D-Bus builds against `expat-dev` and its runtime output depends on `expat`. Split D-Bus development files if its install includes them. Audit actual dependencies and installed paths when pinning the sources.

With an explicit target, a source-package goal builds the declared closure and publishes its outputs. With no target, it delegates to the upstream build. A directory-input recipe starts with a declared input tree and uses the same inventory, split and publication path. Add that input type after the first source builds demonstrate the package contract.
