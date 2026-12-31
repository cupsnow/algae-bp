"""Build standard ar IPKs and install their data members without running scripts."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile

from buildsys.packaging.ipk import archive, inventory


def development(path):
    return (any(part in ('include', 'pkgconfig', 'cmake', 'aclocal') for part in path.parts)
            or path.suffix in ('.a', '.la', '.h') or (path.suffix == '.so' and path.is_symlink()))


def package(ctx, pkg, install):
    output = Path(ctx.settings['IPK_DIR'])
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output) as tmp:
        base = Path(tmp)
        dev = base / 'dev'
        for item in list(install.rglob('*')):
            rel = item.relative_to(install)
            if (item.is_file() or item.is_symlink()) and development(item):
                target = dev / rel
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.move(item, target)
        for item in sorted(install.rglob('*'), reverse=True):
            if item.is_dir() and not item.is_symlink() and not any(item.iterdir()):
                item.rmdir()
        built = []
        for root, name, deps in ((install, pkg.name, pkg.runtime), (dev, pkg.name + '-dev', [pkg.name])):
            if not root.exists():
                continue
            files = list(inventory(root))
            if not files:
                raise ValueError(f'Empty runtime payload: {name}')
            version = f'{pkg.version}-{pkg.release}'
            control = (f'Package: {name}\nVersion: {version}\nArchitecture: {ctx.arch}\n'
                       f'Maintainer: Algae\nDescription: Algae {name}\n')
            if deps:
                control += 'Depends: ' + ', '.join(deps) + '\n'
            meta = base / 'metadata'
            meta.mkdir(exist_ok=True)
            (meta / 'control').write_text(control)
            (base / 'debian-binary').write_text('2.0\n')
            archive(meta, base / 'control.tar.gz')
            archive(root, base / 'data.tar.gz')
            artifact = base / f'{name}_{version}_{ctx.arch}.ipk'
            subprocess.run([ctx.tools['ar'], 'rcD', artifact, 'debian-binary',
                            'control.tar.gz', 'data.tar.gz'], cwd=base, check=True)
            digest = hashlib.sha256(artifact.read_bytes()).hexdigest()
            info = dict(name=name, version=version, architecture=ctx.arch, depends=list(deps),
                        source=str(pkg.source), platform=ctx.settings['APP_PLATFORM'],
                        compiler=ctx.machine, sha256=digest, files=files)
            record = artifact.with_suffix('.json')
            record.write_text(json.dumps(info, indent=2) + '\n')
            built.append((artifact, record))
        for artifact, record in built:
            artifact.replace(output / artifact.name)
            record.replace(output / record.name)
        return [output / artifact.name for artifact, _ in built]


def merge(source, dest, replace=False):
    """Merge without following target symlinks or overwriting another owner."""
    for item in sorted(source.rglob('*')):
        rel = item.relative_to(source)
        target = dest / rel
        if target.parent.resolve() != target.parent or target.is_symlink():
            raise ValueError(f'Unsafe destination link: {target}')
        if item.is_dir() and not item.is_symlink():
            target.mkdir(exist_ok=True)
        elif target.is_dir() or (target.exists() and not replace):
            raise ValueError(f'Conflicting file: {rel}')
        else:
            if target.exists():
                target.unlink()
            shutil.copy2(item, target, follow_symlinks=False)


def install(ctx, artifact, dest, replace=False):
    info = json.loads(artifact.with_suffix('.json').read_text())
    if (info['architecture'] != ctx.arch or
            info['sha256'] != hashlib.sha256(artifact.read_bytes()).hexdigest()):
        raise ValueError(f'IPK verification failed: {artifact}')
    dest.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        with tempfile.TemporaryFile() as payload:
            subprocess.run([ctx.tools['ar'], 'p', artifact, 'data.tar.gz'], stdout=payload, check=True)
            payload.seek(0)
            with tarfile.open(fileobj=payload, mode='r:gz') as tar:
                tar.extractall(tmp, filter='data')
        merge(Path(tmp), dest, replace)
