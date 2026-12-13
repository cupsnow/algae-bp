# Proposed framework architecture

GNU Make owns one dependency graph. Bash handles short, checked shell steps. Python handles structured metadata, paths, archive processing and validation. Borrow Buildroot's small package files, OpenWrt's binary splits and OpenEmbedded's separation of native and target tools without requiring those systems.

```mermaid
flowchart LR
  E[Makefile.new] --> C[Platform and configuration]
  C --> R[Class and package registry]
  R --> G[Make rule graph]
  G --> H[Native tools]
  G --> D[Private target installs]
  D --> P[Python splitter and IPK writer]
  P --> F[Local feed]
  H --> O[Native opkg]
  F --> O
  O --> S[Staging for consumers]
  O --> T[Profile root]
  T --> I[Images]
```

## Source layout and initialization

```text
Makefile
Makefile.new
site.mk
builder/
buildsys/
    main.mk
    core/
        config.mk
        platform.mk
        toolchain.mk
        package.mk
        dependency.mk
        lifecycle.mk
        logging.mk
        help.mk
        checks.mk
    classes/
        generic.mk
        make.mk
        autotools.mk
        cmake.mk
        meson.mk
        kconfig.mk
    packaging/
        ipk.mk
        feed.mk
        opkg.mk
        split-package.py
    platforms/
        bp.mk
        qemuarm64.mk
        ub20.mk
    packages/
        expat/
            expat.mk
        dbus/
            dbus.mk
        zlib/
            zlib.mk
    profiles/
        minimal.mk
        development.mk
    images/
    tests/
```

1. Makefile.new sets help as default before including buildsys/main.mk. Keep Makefile and builder/ independent. Resolve project paths from the entry file. Require invocation from the project root initially.
2. core/config.mk loads trusted optional site.mk before filling defaults with ?=. Command line wins over normal site assignments. Record origins, reject conflicting platform and ABI settings and avoid expanding compiler queries during parsing. Do not import legacy rules. Isolate sites with side effects via an explicit empty site selection.
3. platform.mk selects one registered platform file. Start with bp as compatibility default, qemuarm64 for tests and ub20 for applicable host workflows. toolchain.mk defines deferred probes. checks.mk validates compiler path, tuple, sysroot, linker, host utilities and source availability only for requested work. A host-only target must work without the cross SDK.
4. Load logging.mk, package.mk, dependency.mk and lifecycle.mk before classes. Include packaging/ipk.mk for archive rules, feed.mk for publication and opkg.mk for transactions. split-package.py maps private paths to binary owners. Load sorted package definitions, then the requested profile. Read all registrations before resolving producers. Validate names, graph and class methods, then emit rules and aliases. help.mk reads this registry. images/ depends on completed manifests. tests/ supplies independent fixtures.
5. Use real file prerequisites for content, order-only edges for directory creation and phony entry points for user commands. Keep target-specific context private to avoid propagation to common prerequisites. See [Package API](PACKAGE-API.md).

## Output ownership

```text
build-v2/
    host/
        bin/
            opkg
        lib/
        include/
    qemuarm64/
        build/
        destdir/
        feed/
        staging/
        target/
        manifests/
        logs/
        images/
    bp/
        build/
        destdir/
        feed/
        staging/
        target/
        manifests/
        logs/
        images/
```

Host bin, lib and include hold native tools keyed by host tuple and bootstrap fingerprint. Within each platform reserve a separate generation per ABI (insert a digest directory below the platform when retaining several). Record tuple, CPU features, float ABI, endianness, libc, loader, SDK digest and ABI-affecting options. Refuse an incompatible active tree even if the package architecture string matches.

Within a generation, build/&lt;source&gt; holds writable copies and objects, destdir/&lt;source&gt; is a fresh private install, feed holds indexed archives, staging holds consumer roots and target holds profile roots. manifests records provenance, ownership and root snapshots. logs separates source and stage output. images contains only finalized artifacts and checksums. Never reuse ../build or legacy destdir. Hold a generation lock against cleanup. Validate canonical paths and a framework ownership marker, reject symlink escapes, empty paths, roots, shared directories and source trees. Package clean removes only its own scratch and stamps. Collect unreferenced generations separately after readers finish.

## Lifecycle and freshness

```mermaid
flowchart TD
  A[prepare] --> B[patch] --> C[resolve-build-dependencies]
  C --> D[install-staging-dependencies] --> E[configure]
  E --> F[compile] --> G[install-private-destdir]
  G --> H[split-packages] --> I[generate-ipks] --> J[update-feed]
  J --> K[install-staging]
  J --> L[install-target]
```

Resolve graph edges before execution. The resolve stage verifies the selected producer artifacts and records their digests. Independent producers may run while a consumer prepares. Configure waits for its own installed closure. Either final install is demand-driven. A plain package build ends at feed publication.

| Earliest invalid stage | Input or event | Recovery |
|---|---|---|
| prepare (.stamp_prepared) | sibling commit, submodules, dirty tracked or included untracked bytes, mode or symlink | snapshot again, exclude VCS and generated files by documented policy |
| patch (.stamp_patched) | ordered patch bytes or application options | replay from pristine snapshot |
| resolve and stage | feature, provider, host tool or dependency manifest changes | rebuild closure and replace consumer root |
| configure (.stamp_configured) | class, flags, SDK or staged content changes | recreate build directory and cached probes |
| compile (.stamp_built) | explicit rebuild | rerun compiler backend, then reinstall |
| private install (.stamp_installed) | install arguments or missing payload | install into empty temporary tree |
| split and generate (.stamp_packaged) | file map, revision, metadata or lost IPK | recompute owners and regenerate affected set |
| feed and roots | index, selected profile or overlay drift | publish complete snapshot and reconcile roots |

Compute canonical input manifests on every invocation, update files only on content change and chain stage keys through prior outputs. Include rule and helper versions. Verify expected files against output manifests before accepting stamps. Invalidate descendants before retry. Write stamps by rename after hooks and validation succeed. Record the feed generation consumed separately so unrelated publications do not dirty all consumers. Start conservatively by reconfiguring on any changed build dependency payload. Runtime-only changes refresh roots unless also used for compilation.

Use fail-fast recipes, pipefail for logged pipelines and preserve the failing exit code. Report platform, package, stage, log and retry command. Discard interrupted temporary installs, quarantine damaged databases and retain last good published generations. Never stamp a failed stage.

## Parallel execution

Use the parent jobserver and recursive `+$(MAKE)`. Project recursion must specify `-f Makefile.new`. Upstream Make receives its own directory and Makefile. Avoid shell loops that hide prerequisites. Use jobserver-aware backends where verified, otherwise bound nested tools to one worker or an explicit coordinated budget. Serialize writers per source, feed and root across independent invocations. Finish producer work before locking a root. Pin a feed snapshot and release its writer lock before installation. See [IPK design](IPK-DESIGN.md).
