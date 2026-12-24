"""Build a deterministic IPK and an external installation inventory."""
import gzip
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tarfile
import tempfile


def inventory(root):
    for item in sorted(root.rglob('*')):
        record = {'path': item.relative_to(root).as_posix(),
                  'mode': oct(item.lstat().st_mode & 0o7777)}
        if item.is_symlink():
            target = os.readlink(item)
            if os.path.isabs(target) or root not in item.resolve().parents:
                raise ValueError(f'Link escapes payload: {item} -> {target}')
            record['target'] = target
        elif item.is_file():
            record['md5'] = hashlib.md5(item.read_bytes()).hexdigest()
        elif item.is_dir():
            record['directory'] = True
        else:
            raise ValueError(f'Unsupported file: {item}')
        yield record


def archive(root, output):
    def normalize(member):
        member.uid = member.gid = member.mtime = 0
        member.uname = member.gname = 'root'
        return member

    with gzip.GzipFile(str(output), 'wb', mtime=0) as stream:
        with tarfile.open(fileobj=stream, mode='w') as tar:
            tar.add(root, arcname='.', filter=normalize)


def package(root, output, name, spec, arch):
    version = f"{spec['version']}-{spec.get('release', 1)}"
    files = list(inventory(root))
    if not any('md5' in f or 'target' in f for f in files):
        raise ValueError(f'Empty package: {name}')
    control = (f'Package: {name}\nVersion: {version}\nArchitecture: {arch}\n'
               f'Maintainer: Algae\nDescription: Algae {name}\n')
    if spec.get('depends'):
        control += 'Depends: ' + ', '.join(spec['depends']) + '\n'
    artifact = output / f'{name}_{version}_{arch}.ipk'
    with tempfile.TemporaryDirectory() as tmp:
        base = Path(tmp)
        (base / 'debian-binary').write_text('2.0\n')
        meta = base / 'metadata'
        meta.mkdir()
        (meta / 'control').write_text(control)
        archive(meta, base / 'control.tar.gz')
        archive(root, base / 'data.tar.gz')
        subprocess.run(['ar', 'rcD', artifact, 'debian-binary', 'control.tar.gz', 'data.tar.gz'],
                       cwd=base, check=True)
    manifest = dict(spec, name=name, release=spec.get('release', 1), architecture=arch,
                    platform=os.environ['APP_PLATFORM'], role='primary', files=files,
                    source=os.environ[name + '_DIR'], toolchain=os.environ['TOOLCHAIN'],
                    sha256=hashlib.sha256(artifact.read_bytes()).hexdigest())
    (output / name).mkdir()
    (output / name / 'package.json').write_text(json.dumps(manifest, indent=2) + '\n')
