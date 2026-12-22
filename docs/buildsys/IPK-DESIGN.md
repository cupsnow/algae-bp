# IPK packaging and installation

Assign installed files to outputs with explicit rules. Runtime packages typically own executables, versioned shared libraries, configuration and data. Development packages own headers, linker symlinks and build metadata. Preserve modes and symlinks. Report overlaps and unassigned files, with explicit exclusions for intentionally discarded files.

Generate a sorted `package.json` for each output with name, version, release, build inputs and an installed-file inventory. Record modes, link targets and regular-file MD5s for compatibility. Use SHA-256 for archive and input identity. Normalize archive metadata and validate paths. Publish the IPKs and index as a complete, immutable feed snapshot.

IPK creation is independent of installation. For the proposed offline install proof, pin the native opkg source and its native dependencies. Start with the internal solver and evaluate libsolv if the offline fixtures expose a missing capability. Use the [legacy IPK trial](../ipk.md) to locate representative package inputs. Prove install confinement using explicit offline roots and isolated configuration, status, cache and temporary paths. Initial packages must work with script and intercept execution disabled. Require an execution policy before admitting packages that need those actions.

Install `expat-dev` into the D-Bus development root and let the solver select its matching `expat`. Install `dbus` into a separate target root and check that its Expat runtime archive matches the one in the development root. Record the resolved archives and digests. Validate platform and ABI compatibility before installation.

After the package proof, use `project.json` for additional build inputs, runtime package selection, prebuilt files, generated configuration and required paths. Record SDK libc and loader as base inputs in the first Linux root. Check file ownership, required paths and runtime links before publishing. Native opkg assembles the root. Shipping opkg in the image is a profile choice.
