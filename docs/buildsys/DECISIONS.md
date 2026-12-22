# Design decisions

These choices guide the restart. Validation gates live in the [roadmap](ROADMAP.md). Earlier ADR IDs are retained as references to the preceding design.

| Decision | Earlier ADRs |
| --- | --- |
| Keep a standalone GNU Make entry point alongside legacy. Use declarative recipes and private install trees. | 001–006, 014–015, 020 |
| Use IPKs, indexed local feeds and native opkg for independent development and runtime roots. | 007–011, 019 |
| Track input identity and keep platform and ABI outputs isolated. Retire `APP_BUILD` from new paths. | 012–013, 021 |
| Leave the target unset for upstream package builds. Use explicit `ub20` for a Linux host product. Start the cross-build proof on qemuarm64 with named tools and SDK libc and loader. | 016–018, 023. Supersedes 022. |
| Keep primary, auxiliary and host contexts distinct. Validate same-role dependency resolution and explicit artifact imports once a second product role is introduced. | 024–035 |

## Experiments before freezing interfaces

| Question | Evidence required |
| --- | --- |
| Native opkg closure and solver | Pin source and dependencies. Prove offline transitive install, conflict handling and version ordering. |
| Development root and package discovery | Confirm relocated pkg-config output and check that a planted undeclared dependency cannot satisfy D-Bus configure. |
| Local package revisions | Define how changed bytes get a distinct release or snapshot identity. Exercise rebuild, upgrade and rollback before supporting live upgrades. |
| Image policy and scripts | Derive the first `project.json` schema from a QEMU image fixture. Establish an execution policy when a selected package needs install scripts. |
| Multi-role SDK and package ABI | Confirm the target and SDK, prove the link, then choose role qualifiers, ABI metadata and override details. |
