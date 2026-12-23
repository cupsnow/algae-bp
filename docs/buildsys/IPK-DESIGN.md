# Distribution and IPKs

The proposed `project.json` policy selects the outputs, runtime packages, prebuilt files, generated configuration and required paths. Keep the exact schema open until a representative product is described.

| Deliverable | Delivery steps |
| --- | --- |
| IPK set | Build selected producers or ingest declared directory inputs, split and inventory their files, then publish the requested IPKs together. Finish here for a package-only project. |
| Root filesystem or image | Assemble the selected runtime closure into a fresh tree. Include the recorded base libraries and loader, prebuilt files and generated configuration. Validate the tree before producing platform images. |
| Both | Use the same recorded runtime payloads for packaging and image assembly. Record any image-only transformations. |

## Ownership and inventory

Start from a fresh private install or a declared directory. Assign each file or link to an output. Runtime packages own executables, versioned libraries, configuration and data. Development outputs own headers, linker symlinks, build metadata and any shipped static archives. Reject ambiguous ownership, unsafe paths and unexplained omissions. Preserve modes and links.

Generate `package.json` per output with name, version, release, source and build inputs, installed paths, modes, regular-file MD5 checksums and symlink targets. Record architecture and ABI compatibility. Use SHA-256 for artifact identity. Normalize timestamps and archive member ordering, then validate the control metadata and payload before publication.

## Installation methods

Each component can choose how to populate development and runtime roots. Expose both settings through recipe defaults so `site.mk` or the command line can override them.

```make
expat_STAGING_METHOD ?= ipk
expat_TARGET_METHOD  ?= ipk
busybox_TARGET_METHOD ?= direct
```

- **ipk** — Prefer this for reusable libraries and applications. Build missing archives from private installs. Reuse compatible IPKs by digest across consumers and runtime assembly. For example, staging `expat-dev` pulls in its matching `expat`. A target requesting D-Bus consumes the same runtime IPK without the development package.
- **direct** — Run the component's install action with `BUILD_SYSROOT` or `TARGET_ROOTFS` as its destination. The recipe maps that path to the upstream install variable and selects the appropriate files for the destination. No intermediate archive is required.

For either method, resolve declared dependencies, track installed files and ownership, detect conflicts and invalidate affected roots on input changes. Assemble in a fresh working root, check each install against existing owners and discard failed generations before publication. Apply image transformations to a private copy and verify required paths and runtime links.

IPK assembly may use build-system extraction or native opkg with isolated offline state. Shipping opkg on the device remains a product choice. A [one-off install](PACKAGE-API.md#install-into-a-test-directory) uses a caller-specified destination independently of image assembly.
