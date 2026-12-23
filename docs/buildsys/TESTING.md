# Proposed acceptance checks

All checks are pending. For each run record the invocation, effective settings, source revisions, tool versions, observed results and artifact digests where applicable.

| Case | Expected result |
| --- | --- |
| Omitted or empty platform | Compare upstream defaults, outputs and exit status against a direct build in an isolated reference tree. A legacy site default cannot trigger cross compilation. |
| Source preservation | Exercise an out-of-tree fixture and a component that generates files beside its sources. Test both with and without a platform. Compare all original paths, contents, modes and links, including untracked files, before and after success, failure and cleanup. Verify a removed input disappears from the refreshed copy. |
| Explicit host | `ub20` selects native tools. A fixture using an installed host library reports its origin. |
| Cross selection | Help and configuration work without an SDK. A build diagnoses a missing or incompatible compiler. A planted host library cannot satisfy a target dependency. |
| Paths | Test with and without `site.mk`. Redirect the work root, component source, SDK and output directory. Check derived workspace and compiler paths, command-line precedence and explicitly empty values. Verify that redirecting `BUILDDIR2` moves package work while staging stays under `BUILDDIR`. Diagnose conflicting mutable directories. |
| Roles | Primary aliases build once. Unsupported roles and role requests without a platform fail. Concurrent instances keep their flags, files and dependencies separate. |
| ABI variants | Check plain `primary` and `mcu` directories. Build `primary-aarch64` and `primary-armhf` together and verify separate work, staging and package paths. Reject directory name collisions. Change the ABI under a plain role name and verify incompatible outputs are rebuilt. |
| Dependencies | Missing producers, duplicates and cycles fail before configure. Removing a declared dependency from a clean fixture exposes the missing input. |
| Freshness | Repeat unchanged, change a flag, edit a source with its timestamp restored and replace an imported artifact. Check affected consumers and retry interrupted publication. |
| Test installation | Exercise `busybox@install` with an absolute destination containing spaces and a relative destination. Verify `CONFIG_PREFIX`, explicit role selection, prerequisite isolation and preservation of unrelated files. Reject empty destinations and protected paths. |
| Mixed assembly | Stage from IPKs and install directly to a runtime root. Check ownership conflicts and recovery after a failed install. With both methods set to `ipk`, compare runtime archive digests across roots. |
| IPK-only distribution | Run without opkg. Inspect dependency metadata, ownership, modes, links and checksums. Compare two clean builds and check that a removed file disappears. |
| Image distribution | Verify required paths, link resolution, absence of development leakage and ownership after transformations. Boot the selected target and exercise its services. |
