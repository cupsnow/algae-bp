# Build system plan

Start from the [project requirements](../buildsystem.md) and the [existing Makefile](EXISTING-BUILDER.md). This is a fresh design. Earlier implementation phases and their results are retired. All acceptance checks are pending.

## What a request means

The examples show proposed Make arguments. The new entry point is still open.

| Request                                 | Expected behavior                                                                                                     |
| --------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| `zlib`                                  | Run the upstream build out of tree, or in a private source copy if required. Return its result. |
| `APP_PLATFORM=ub20 zlib`                | Build zlib as a managed product for the current Linux host. Installed host libraries may participate.                 |
| `APP_PLATFORM=qemuarm64 zlib`           | Build the primary Linux instance with the selected AArch64 toolchain.                                                 |
| `APP_PLATFORM=bp zlib@primary zlib@mcu` | Illustrative dual build, available only if the platform and package both support the MCU role.                        |
| `APP_PLATFORM=qemuarm64 dist`           | Provisional delivery command for project-selected IPKs or images.                   |

There is **no default platform**. An explicit platform enables managed builds. A role selects a processor context within that platform. Packaging and distribution are separate requests. Creating an IPK requires no opkg installation step.

## Test a component installation

Proposed command for a one-off install into a local directory

```sh
make DESTDIR="$PWD/destdir-busybox" busybox@install
```

This uses the upstream build by default. Add `APP_PLATFORM=bp` to test the primary board build. The [install goal](PACKAGE-API.md#install-into-a-test-directory) directs only the requested component to the test directory.

## Design guide

- [Architecture](ARCHITECTURE.md) describes the [source tree](ARCHITECTURE.md#proposed-source-layout), [generated directories](ARCHITECTURE.md#generated-layout), dispatch and local configuration.
- [Roles and instances](ROLES-AND-INSTANCES.md) explains how one recipe serves different processors.
- [Package contract](PACKAGE-API.md) defines package paths, actions and dependencies.
- [Distribution and IPKs](IPK-DESIGN.md) covers inventory, final packages and images.
- [Decisions](DECISIONS.md) lists commitments and open choices.
- [Roadmap](ROADMAP.md) and [acceptance checks](TESTING.md) describe how to evaluate the design.
- [Migration inventory](MIGRATION.md) and [handoff](CODEX-HANDOFF.md) support future porting.
