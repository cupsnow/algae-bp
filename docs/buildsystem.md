# Build system rework plan

## Requirements

- Keep `APP_PLATFORM` and `APP_ATTR` for convenient target selection.
- Use `project.json` for additional build instructions, runtime package/file
  selection, and required-file checks in the final rootfs.
- Generate `package.json` with package name, version, build information,
  installed-file inventory, and file MD5 checksums.
- Group Makefile sections by package and build stage.
- Package either a built package or a specified directory, initially as IPKs
  for opkg.
- Keep `BUILD_SYSROOT` as the target development root used during builds.
- Assemble the final runtime rootfs from a selected subset of build output,
  prebuilt files, and generated configuration.

“Whether a package file existed in rootfs” is interpreted as both selection
policy and validation: declare which packages/files belong in the image, then
check required paths in the assembled rootfs. This interpretation remains a
design assumption.

