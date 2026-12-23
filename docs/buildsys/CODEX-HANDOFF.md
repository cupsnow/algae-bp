# Planning handoff

Read the [overview](README.md), [legacy behavior](EXISTING-BUILDER.md) and [decisions](DECISIONS.md) first. Start from the current requirements. Previous experiments supply no completion evidence for this plan.

The first design question is how to preserve upstream build behavior and keep the original source tree read-only when the caller omits the platform. Compare that behavior with explicit host and cross requests, including a site file with its own platform fallback. Use the [roadmap](ROADMAP.md) for subsequent questions and [testing plan](TESTING.md) for evidence.
