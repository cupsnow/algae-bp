# First implementation change

Start at milestone 1 of the [restart roadmap](ROADMAP.md). Review the [current builder](EXISTING-BUILDER.md) and [configuration design](ARCHITECTURE.md) first.

1. Inspect the current worktree and applicable repository instructions. Preserve unrelated changes.
2. Create a fresh standalone entry point, rules and tests.
3. Implement help, config and check. Exercise upstream dispatch with no target, explicit `ub20` and `qemuarm64` selection, and site path redirection. Report effective settings and origins. Probe tools only during check or build.
4. Exercise milestone 1 from a clean output directory and record the results. Keep packaging, image assembly and auxiliary role implementation for their roadmap milestones.

The root Makefile, sibling source trees and legacy outputs remain outside the first change. Review the legacy cleanup rules before running cleanup commands.
