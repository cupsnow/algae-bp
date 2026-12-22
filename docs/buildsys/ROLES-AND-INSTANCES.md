# Roles and package instances

Start with one product role, `primary`, and a separate host context for native build tools. Add auxiliary roles after the Linux package proof.

A platform maps roles to named toolchains and capabilities. A package instance combines platform, role and source package. Its outputs also record toolchain and ABI identity. A source defaults to supporting `primary` and can declare additional supported roles. Use `package@role` for an explicit role and an unqualified name for `primary`. Reject unsupported package and role combinations before scheduling.

Resolve binary dependencies within the consumer role and ABI. Keep workspaces, feeds and installation roots scoped to compatible instances. Allow staging-only contexts for bare-metal libraries. Cross-role firmware transfer uses declared artifact exports and imports. Include the edge in dependency ordering and cycle checks, and use the exported content digest to invalidate the consumer.

The first multi-role proof builds `zlib@primary` and `zlib@mcu` concurrently from one source definition, using a confirmed MCU SDK and a real link fixture. Consider `Z_SOLO` only after confirming the consumer API and target requirements. Then prove that changed firmware bytes trigger repackaging of their Linux consumer. Defer role-specific override syntax until the proof establishes what needs overriding.
