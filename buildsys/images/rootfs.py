"""Assemble a fresh overlay from the same private installs used for IPKs."""
import shutil


def assemble(roots, output, required):
    output.mkdir()
    owners = {}
    for name, root in roots.items():
        for source in sorted(root.rglob('*')):
            rel = source.relative_to(root)
            dest = output / rel
            if rel in owners and (source.is_symlink() or dest.is_symlink()
                                  or not source.is_dir() or not dest.is_dir()):
                raise ValueError(f'Conflict at {rel}: {owners[rel]} and {name}')
            owners[rel] = name
            if source.is_symlink() or source.is_file():
                shutil.copy2(source, dest, follow_symlinks=False)
            else:
                dest.mkdir(exist_ok=True)
                shutil.copymode(source, dest)
    for rel in required:
        target = (output / rel).resolve()
        if output not in target.parents or not target.exists():
            raise ValueError(f'Missing or unsafe required path: {rel}')
