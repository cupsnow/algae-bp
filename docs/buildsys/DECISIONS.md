# Design decisions

This plan supersedes the earlier phase sequence. No implementation or acceptance result carries forward.

| Decision | Reason |
| --- | --- |
| Leave the platform unset unless the caller selects one | Developers can invoke the upstream build with its normal behavior. |
| Treat `ub20` as an explicit host product | Host-installed libraries can affect the resulting binaries. Record that dependency when comparing builds. |
| Register one source and resolve instances on demand | Different processors can share source while keeping incompatible build state separate. |
| Let packages assign paths and honor site overrides | Existing sources span the repository and sibling checkouts. Sites may redirect inputs and destinations. |
| Keep `dist` provisional and confine it to the public Make goal | Name internal rules, variables and scripts after their operations, such as packaging, root filesystem assembly and image creation. Renaming the goal should require only an entry-point change. |

Define cleanup by the files it owns. Any future `distclean` goal needs an explicit scope independent of the delivery command.

Open choices include the final delivery goal name, the new entry point, exact recipe and project syntax, local release numbering, and which product first needs multiple processor roles. Test these choices against the [acceptance checks](TESTING.md) before fixing the interface.
