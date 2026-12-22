# Restart roadmap

All milestones are pending. Record the source and SDK revisions, commands and results as each gate is exercised.

| Milestone | Work | Exit gate |
| --- | --- | --- |
| 1. Standalone entry | Create a fresh entry point for help, config and check. Exercise package-native dispatch, explicit host and cross selection, and site path overrides. | Help and config work without a cross SDK. Check diagnoses a missing SDK. The package fixture runs upstream with no platform selected. An explicit qemuarm64 selection identifies the intended compiler. |
| 2. First package | Pin native opkg and Expat inputs. Build Expat, split runtime and development IPKs, generate inventories and publish a local snapshot. | Native opkg installs `expat-dev` and its matching runtime into a clean offline root. An unchanged repeat reuses valid outputs. |
| 3. Linux package proof | Add the D-Bus recipe and wire staging before Meson configure. Assemble a separate runtime root. | D-Bus resolves Expat from declared staging. The runtime root resolves the same Expat runtime IPK and omits development files. Changes and interrupted builds pass the retry and invalidation checks. |
| 4. QEMU image | Add directory inputs and `project.json` image assembly. Record base files and generate a bootable qemuarm64 image. | Validate the image inventory and required paths, boot in QEMU and smoke-test D-Bus. |
| 5. Expand coverage | Run the multi-role proof when an MCU SDK and consumer are confirmed. Port packages in dependency order and migrate board image workflows. | Each affected workflow has a recorded parity result. BeaglePlay image changes pass hardware boot and device checks. |
| 6. Cutover | Update CI and downstream entry points after parity is verified. Rehearse rollback. | The last legacy revision and image remain usable during the agreed rollback window. |

See [testing](TESTING.md) for required evidence and [migration](MIGRATION.md) for port order. The multi-role proof applies to workflows that depend on auxiliary roles.
