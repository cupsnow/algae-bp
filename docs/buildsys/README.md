# algae-bp build system plan

Start a new builder alongside the root Makefile. Build packages from declared inputs, record every installed file, and assemble reproducible runtime roots from selected packages.

This plan starts fresh. Create a fresh entry point, rules, tests and output state. All [milestones](ROADMAP.md) are pending.

The first end-to-end milestone is qemuarm64 Expat and D-Bus. A clean D-Bus build must find Expat through its declared IPK dependencies. A separate runtime root must install D-Bus and resolve the same Expat runtime archive without pulling in development files. Keep the legacy build and dist commands available throughout the migration.

| Document | Contents |
| --- | --- |
| [Existing builder](EXISTING-BUILDER.md) | Source references and compatibility baseline |
| [Architecture](ARCHITECTURE.md) | Configuration, build lifecycle and output isolation |
| [Package API](PACKAGE-API.md) | Recipe inputs, outputs and dependency resolution |
| [IPK design](IPK-DESIGN.md) | Inventories, feeds and offline installation |
| [Roles and instances](ROLES-AND-INSTANCES.md) | Later Linux and MCU integration |
| [Decisions](DECISIONS.md) | Design choices and outstanding experiments |
| [Roadmap](ROADMAP.md) | Milestones and exit gates |
| [Testing](TESTING.md) | Acceptance evidence |
| [Migration](MIGRATION.md) | Port order and cutover |
| [Implementation handoff](CODEX-HANDOFF.md) | Scope of the first implementation change |
