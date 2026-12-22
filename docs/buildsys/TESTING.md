# Acceptance checks

These checks are for the new implementation. Start with fresh test fixtures and output state.

| Area | Check and expected result |
| --- | --- |
| Configuration | Omitting the platform runs the declared upstream command. Explicit `ub20` uses host tools and can use declared host libraries. qemuarm64 selects its named toolchain. Verify site source and destination redirection, command-line precedence and reported origins. Help and config work with no SDK and create no build products. Unknown configurations fail clearly. |
| Dependency graph | Reject missing producers, duplicate producers and cycles. Parallel builds wait for installed build dependencies before configure. |
| Package output | Verify archive identity, metadata, contents, modes, links and inventory MD5s. Confirm identical archive bytes for identical normalized inputs. Reject overlaps and invalid paths. |
| Offline installation | Install into disposable absolute roots. Confirm transitive resolution, isolated state, no script execution, expected conflict behavior and rejection of incompatible packages. |
| Expat and D-Bus | From clean outputs, configure and build D-Bus using declared Expat staging. Remove the dependency from a negative fixture and verify an unrelated host copy cannot satisfy it. Install D-Bus into a separate runtime root and compare the Expat archive digest. Check for development file leakage. |
| Incremental builds | Repeat without edits, then change a source, a flag and a dependency archive in separate runs. Check which stages rerun. Remove an installed file and check the next archive. Interrupt a publication and verify retry produces a complete generation. |
| Image | Check required paths, file ownership and the loader. Boot QEMU and exercise D-Bus. Compare the runtime inventory with the profile. |
| Multi-role | Build both zlib instances together. Verify compiler and output isolation, foreign ABI rejection, MCU link success and firmware-driven invalidation. |
| Legacy compatibility | Run representative legacy and new commands against the same input revisions. Compare relevant payloads and confirm each builder owns its own outputs. Verify rollback before default cutover. |

For each milestone, save the commands, source and toolchain pins, relevant logs, output digests and results. Record skipped checks with their missing prerequisites.
