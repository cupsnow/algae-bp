# Architecture decisions

## Accepted direction

Each record is accepted for design. Implementation and validation status is tracked in the roadmap. IDs remain stable. Supersede a decision with a linked record and evidence when its assumptions change.

| ID and title | Status | Context | Decision | Alternative considered | Consequence | Validation needed |
|---|---|---|---|---|---|---|
| ADR-001 — Side-by-side migration. | Accepted | Production images must keep building | Port beside legacy | Rewrite in place | Two paths need regression checks | Build both from one source snapshot |
| ADR-002 — GNU Make as build engine. | Accepted | Existing recipes rely on Make | Keep scheduling in GNU Make | BitBake or Buildroot migration | Requires explicit graph validation | Trace a parallel diamond |
| ADR-003 — Independent Makefile.new entry point. | Accepted | Legacy parsing probes SDKs | Use Makefile.new independently | Include root rules | Duplicate a few defaults | Hide legacy build outputs |
| ADR-004 — Declarative package definitions. | Accepted | Recipes repeat metadata | Register named sources and binaries | Handwritten per-target rules | Early schema errors | Reject duplicate producers |
| ADR-005 — Reusable package build classes. | Accepted | Upstream build systems differ | Share lifecycle methods by class | One giant macro | Special hooks need boundaries | Port Autotools and Meson |
| ADR-006 — Private DESTDIR installation. | Accepted | Shared installs obscure provenance | Capture one private tree per source instance | Direct sysroot writes | More scratch space | Compare before and after file lists |
| ADR-007 — IPK as standard binary package format. | Accepted | Trial already creates IPKs | Standardize the archive envelope | Keep tar-only distribution | Need versioned metadata | Inspect and install a fixture |
| ADR-008 — IPK installation for staging and target. | Accepted | Compiler and device must agree | Install both from a common feed | Copy development files directly | Requires correct splits | Compare runtime archive digests |
| ADR-009 — Native host opkg. | Accepted | Target tools cannot bootstrap staging | Build a native installer | Run target opkg via emulator | Native dependency maintenance | Run without a target executable |
| ADR-010 — Local package feeds. | Accepted | Sibling builds supply local artifacts | Publish indexed local snapshots | Explicit archive lists | Index synchronization cost | Resolve a transitive dependency offline |
| ADR-011 — Independent staging and target databases. | Accepted | Each root has different contents | Separate state and locks | Share status files | Additional storage | Remove from one root only |
| ADR-012 — Platform and ABI isolation. | Accepted | bp and QEMU share CPU names | Partition by platform, role and ABI (ADR-029) | Reuse APP_BUILD alone | Fewer cache hits | Reject a foreign generation |
| ADR-013 — Incremental lifecycle stamps. | Accepted | Rebuilding everything is expensive | Use input-keyed file stamps | Presence-only markers | Hashing cost | Change a dirty file and interrupt retry |
| ADR-014 — GNU Make jobserver-aware parallelism. | Accepted | Recursive builds oversubscribe | Inherit jobserver tokens | Fixed nested -j20 | Backend support varies | Measure worker count |
| ADR-015 — Existing external source layout compatibility. | Accepted | Sources live in siblings | Keep configurable sibling discovery | Vendor all sources | Need immutable snapshots | Compare external Git status |
| ADR-016 — Initial toolchain-provided libc. | Accepted | Trial omits base libraries | Keep SDK libc and loader initially | Package libc immediately | External ABI contract | Check interpreter and symbol versions |
| ADR-017 — qemuarm64 as initial reference platform. | Accepted | Board access is scarce | Start with qemuarm64 | Start on bp hardware | Hardware coverage deferred | Boot reference image before cutover |
| ADR-018 — Expat and D-Bus as initial integration milestone. | Accepted | Runtime trial provides fixtures | Prove Expat then D-Bus | Start with whole distro | Limited initial class coverage | Verify both closures and an edit |
| ADR-019 — Optional runtime opkg. | Accepted | Appliances can be immutable | Make runtime opkg optional | Require it in every image | Two profile modes | Boot and inventory both |
| ADR-020 — Gradual retirement of the legacy builder. | Accepted | Downstream scripts need stability | Retire only after parity and rollback | Immediate replacement | Extended support window | Rehearse fallback on last release |
| ADR-021 — Retire APP_BUILD | Accepted | Same CPU can hide different build inputs | Isolate by platform, role and ABI | Shared architecture directory | More separate builds | Compare bp and QEMU paths |
| ADR-022 — Native fallback | Accepted | Host products reuse board package rules | Omitted platform defaults to ub20 with implicit native tools | Default to bp | Board scripts must select their platform | Compare omitted and explicit ub20 without SDKs |
| ADR-023 — Named toolchains | Accepted | One board can contain Linux and MCU processors | Map platform roles to named toolchains. Apply the mapping to each package instance (ADR-024 and ADR-025) | Global compiler prefix | Each role needs appropriate checks | Build Linux and firmware concurrently without flag leakage |

| ADR-024 — Role-scoped instances | Accepted | Libraries serve multiple processor contexts | Schedule platform, role and source instances | Duplicate recipes or global package state | Each instance owns lifecycle and outputs | Build both zlib instances from one definition |
| ADR-025 — Multiple supported roles | Accepted | Source compatibility differs across roles | Declare ROLES with an implicit primary and intersect platform roles | Singular selector or eager all-role builds | Auxiliary-only sources require explicit targets | Check primary aliases and role rejection |
| ADR-026 — Qualified Make targets | Accepted | Parallel builds need explicit names | Use package@role with generated lifecycle and primary aliases | Recursive platform switching | Reserve separators and suffixes | Reject target collisions and unknown roles |
| ADR-027 — Same-role dependency inheritance | Accepted | Multiple feeds can contain zlib-dev | Resolve binary names through the consumer's role and ABI | Global dependency registry | Producers can differ per role | Reject a primary producer for MCU staging |
| ADR-028 — Explicit artifact imports | Accepted | Linux must ship MCU firmware | Transfer declared checksum-tracked artifacts | Import foreign sysroot | Artifact edges participate in cycle checks and invalidation | Verify Linux package reacts to changed MCU export |
| ADR-029 — Independent build trees | Accepted | Shared compilers can target different ABIs | Key paths by platform, role, ABI and input identity | Reuse architecture directories | Immutable cache reuse needs matching inputs | Check concurrent writes and scoped cleanup |
| ADR-030 — Role-scoped IPK feeds | Accepted | Same binary names can carry incompatible payloads | Pin per-role and ABI feeds and lock independent roots | Global feed and database | Verify full ABI before installation | Test incompatible archive and feed rejection |
| ADR-031 — Staging-only roles | Accepted | Bare-metal development needs no runtime root | Declare capabilities and install development IPKs with native opkg | Require target opkg on each role | Unsupported runtime goals fail early | Install MCU archive offline and reject runtime target |
| ADR-032 — Native host context | Accepted | Build tools execute on the host across products | Key bootstrap tools by host compatibility and inputs | Treat ub20 products as bootstrap tools | Separate tool and target search paths | Build host tool with concurrent product roles |
| ADR-033 — Role variable resolution | Accepted | Packages need shared defaults and overrides | Compose lists and use defined scalar replacements, with explicit list replacement | Duplicate all package metadata | Defined-empty semantics need tests | Verify flag order and list clearing |
| ADR-034 — Instance lifecycle and invalidation | Accepted | Changes can affect one role or a foreign artifact consumer | Fingerprint effective inputs and exported content per instance | Timestamp-only build and global rebuild | Retry and cleanup need ownership and locks | Edit one role, shared source and imported artifact separately |
| ADR-035 — Scoped toolchain overrides | Accepted | Global prefix overrides leak across roles | Scope generic overrides to primary cross and retain named inputs and diagnostics | Global compiler environment | Record origins and validate ABI | Test precedence, conflict and independent role probes |

See [Roles and instances](ROLES-AND-INSTANCES.md) and [platform selection](ARCHITECTURE.md#platform-and-toolchain-selection) for proposed syntax.

## Open questions and recommended experiments

These defaults remain provisional. Record the pinned version, command, observed result and affected ADR before closing each question. Use [IPK design](IPK-DESIGN.md) for the proposed implementation and [Testing](TESTING.md) for acceptance.

| Question | Recommended first approach versus alternative | Tradeoff and validation plan |
|---|---|---|
| Native opkg bootstrap dependency closure. | Pin native gzip stack versus system libraries | More build time buys isolation. Inspect link and configure logs on a minimal host |
| Internal opkg solver versus libsolv. | Try internal then libsolv versus requiring libsolv | Smaller closure may lose features. Compare provider and upgrade fixtures |
| Shared staging versus per-package staging sysroots. | Consumer roots versus shared mutable tree | Spend disk for isolation. Measure repeated installs and planted-header rejection |
| Package revision strategy for local rebuilds. | Monotonic ledger versus hash suffix | State buys ordering. Test r9, r10, rollback and dirty edits |
| Automatic ELF runtime dependency discovery. | Audit readelf output versus auto-injecting dependencies | Manual edges cover plugins. Compare missing DT_NEEDED reports |
| Shared library SONAME handling. | Map SONAME to unique provider versus filename matching | More metadata reduces false matches. Break a major version |
| Sysroot relocation. | Use target-relative prefixes versus rewriting every path | Less rewriting leaves upstream bugs. Move a staging snapshot and relink |
| pkg-config cross-compilation behavior. | Restrict LIBDIR versus augment PATH | May hide legitimate metadata. Check pkg-config output for double prefixes and host leaks |
| CMake package metadata relocation. | Use root-aware imported targets versus regex replacement | Requires upstream fixes. Move prefix and build a tiny find_package consumer |
| Toolchain-provided libc ownership. | Manifest the base versus early libc packaging | Simpler bootstrap weakens solver coverage. Test a mismatched loader |
| Installation scripts in offline roots. | Defer reviewed actions versus emulation | More first-boot work. Verify no child execution and repeat boot safely |
| Package manifests. | Sorted JSON plus hashes versus status only | Extra storage enables audit. Reconstruct owners from archives and compare |
| File ownership conflicts. | Fail overlaps versus last writer wins | Manual exceptions needed. Exercise BusyBox collisions |
| Package removal and upgrades. | Fresh roots versus in-place upgrades | More I/O avoids stale files. Compare deletion and conffile behavior |
| Incremental invalidation strategy. | Full content fingerprints versus timestamps | Hashing costs time. Edit bytes with restored mtime |
| Build dependency leakage. | Restrict search roots versus post-build lint only | Harder setup catches leaks early. Remove declared Expat and plant a host copy |
| Feed locking. | Locked snapshot switch versus live index edits | Retains old data. Interrupt publication during simultaneous update |
| Parallel installation behavior. | One writer per root versus one global mutex | More lock management. Stress independent roots and shared readers |
| Reproducible package generation. | Normalize inputs and timestamps versus accepting byte drift | Extra tooling. Compare ar and gzip members across paths |
| ABI compatibility across platforms. | Strict ABI keys versus CPU-only feeds | Duplicated packages. Attempt bp and QEMU cross-installation |
| Compatibility with existing package archives. | Read legacy archives as fixtures versus ongoing dual publication | Old consumers need transition. Compare stripped paths, links and modes |
| Real bp auxiliary role and zlib API surface | Confirm SDK, ABI, startup/linker inputs and streaming-only requirements | Verify allocators and headers, link a fixture and measure firmware resources before adopting the example |
| Role architecture token and artifact helper details | Prototype generated tokens, exact export selector and manifest-backed path resolver | Verify pinned opkg parser and manifest compatibility, generated target names and concurrent consumption |
