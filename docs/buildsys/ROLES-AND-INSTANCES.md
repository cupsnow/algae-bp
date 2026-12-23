# Roles and package instances

A platform describes a product. Each role names one execution context within it and selects a toolchain, SDK, ABI flags and capabilities. A source recipe describes what can be built. A managed instance is the combination of **platform, role and source package**.

| Request | Resolution |
| --- | --- |
| `zlib` with no platform | Delegate to upstream. No managed instance exists. |
| `APP_PLATFORM=ub20 zlib` | Native Linux product instance `ub20/primary/zlib` |
| `APP_PLATFORM=bp zlib` or `APP_PLATFORM=bp zlib@primary` | The same instance `bp/primary/zlib`, scheduled once |
| `APP_PLATFORM=bp zlib@mcu` | A separate instance if both bp and zlib declare MCU support |
| `zlib@mcu` with no platform | Report that a platform is required to resolve the role |

A recipe defaults to supporting `primary`. Its declared role list can also restrict it to auxiliary processors. Build only requested instances and their dependencies. The primary role is a default **within an explicitly selected platform**.

## Role directory names

Use the role name alone when the platform builds one ABI for that role. If a future platform needs concurrent ABIs, assign a stable `ABI_VARIANT` label to each variant of that role. Append it with a hyphen. Use `@` for package selectors such as `zlib@mcu`. Reserve `install` as an action name so `package@install` and `package@role@install` are unambiguous.

| Platform | Role | ABI variant | Role directory |
| --- | --- | --- | --- |
| bp | primary | omitted | `primary` |
| future-platform | primary | aarch64 | `primary-aarch64` |
| future-platform | primary | armhf | `primary-armhf` |
| future-platform | mcu | omitted | `mcu` |

Schedule each requested variant independently. Derive the directory name from the declared role and variant, and reject collisions before writing files. For example, a role named `primary-armhf` would collide with the `armhf` variant of `primary`. Keep the role, optional label and effective ABI as separate metadata fields. Check compatibility using the effective ABI even when the label is omitted.

## Example with two processors

Suppose Linux and firmware both consume zlib. Register the source once. Build the Linux shared library and the MCU static library in independent workspaces with their own compiler settings and development roots. An MCU role may support development staging alone. Confirm the SDK, allocator, API requirements and a successful firmware link before adopting a streaming-only variant such as `Z_SOLO`.

Resolve each library dependency in the consumer's role and ABI. A native code generator is an explicit host-tool dependency, including when the product itself is `ub20`. If Linux ships firmware, the MCU instance exports a named file and the Linux recipe imports that file by digest. Include this edge in ordering, cycle detection and rebuild decisions. A firmware change should repackage the Linux consumer without sharing either processor's sysroot.
