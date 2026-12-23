# Planning priorities

All work below is proposed. The order follows dependencies between design questions.

| Question | Evidence needed |
| --- | --- |
| Does dispatch preserve upstream behavior? | Compare direct invocation and delegated invocation of a small package with no platform. Repeat with a site file that declares a legacy platform default. |
| Can one recipe serve host and cross builds? | Build a representative library for explicit `ub20` and `qemuarm64`. Inspect compiler selection, dependency origins, ABI and independent paths. |
| Can a consumer build from declared inputs? | Use Expat and D-Bus as candidates. Demonstrate clean dependency staging, configure ordering and correct invalidation. |
| Can the builder deliver the selected artifacts? | Start with an IPK-only project. Verify the package inventory and repeatability. Exercise image assembly separately against a Linux profile. |
| Does the model handle a second processor? | Confirm a concrete SDK and consumer. Build two instances together, link the firmware and test artifact import. |

Use the [acceptance checks](TESTING.md) to record results as work proceeds. Migrate individual workflows after comparing them with the [existing builder](EXISTING-BUILDER.md).
