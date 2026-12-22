# Side-by-side migration

Keep the root Makefile and legacy dist workflow available while recipes move. Use separate new-builder output paths and configurable sibling sources. Compare the workflows from the same inputs. Preserve intentional redirection of sources and destinations via trusted site settings. Verify the effective paths before comparing outputs.

## Port order

1. Prove Expat and D-Bus, then assemble and boot a reference qemuarm64 image.
2. Port foundational libraries in dependency order. Start with packages needed by the selected image. Examples include attr before acl and libnl before iw.
3. Port system utilities, networking, graphics and applications as their prerequisites become available. Verify service setup, generated configuration, modes and ownership as each workflow moves.
4. Validate firmware workflows against the role design when they are in scope. Migrate kernels, bootloaders, device trees and board images after the corresponding userspace workflows are stable.

For each port, record the legacy invocation, source pins, build and runtime dependencies, installed outputs and parity checks. Track outstanding differences with the affected image or consumer. Discover further candidates from the current Makefile and the image profiles during porting.

Switch defaults after the affected QEMU and board workflows pass, CI and downstream invocations are updated, and rollback is rehearsed. Retain a known-good legacy revision and image for the agreed rollback period. Retire legacy rules in a separate change.
