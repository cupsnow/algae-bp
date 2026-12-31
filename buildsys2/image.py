"""Assemble a runtime tree from selected IPKs and make a root-owned ext4 image."""
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile

from . import ipk
from .plan import closure


def target(root, relative):
    path = Path(relative)
    if path.is_absolute() or '..' in path.parts or not path.parts:
        raise ValueError(f'Invalid target path: {relative}')
    result = root / path
    if result.parent.resolve() != result.parent or result.is_symlink():
        raise ValueError(f'Unsafe target link: {relative}')
    return result


def new_file(root, relative):
    path = target(root, relative)
    if path.exists():
        raise ValueError(f'Conflicting file: {relative}')
    path.parent.mkdir(parents=True, exist_ok=True)
    return path


def overlay(ctx, root):
    for name in ctx.data.get('directories', []):
        target(root, name).mkdir(parents=True, exist_ok=True)
    for name, value in ctx.data.get('prebuilt', {}).items():
        source = Path(value.format_map(ctx.settings)).resolve(strict=True)
        if source.is_dir():
            directory = target(root, name)
            directory.mkdir(parents=True, exist_ok=True)
            ipk.merge(source, directory)
        else:
            shutil.copy2(source, new_file(root, name))
    for name, text in ctx.data.get('files', {}).items():
        new_file(root, name).write_text(text)


def runtime_libraries(ctx, root):
    """Follow PT_INTERP and DT_NEEDED without executing target binaries."""
    dirs = [root / rel for rel in ('lib', 'lib64', 'usr/lib', 'usr/lib64')]
    pending = [p for p in root.rglob('*') if not p.is_symlink() and p.is_file()]
    seen = set()
    while pending:
        binary = pending.pop()
        if binary in seen:
            continue
        seen.add(binary)
        with binary.open('rb') as f:
            if f.read(4) != b'\x7fELF':
                continue
        report = subprocess.check_output([ctx.tools['readelf'], '-Wld', binary],
                                         text=True, env={**ctx.env, 'LC_ALL': 'C'})
        needed = re.findall(r'\(NEEDED\).*?\[(.*?)\]', report)
        interpreter = re.search(r'Requesting program interpreter: (.*?)\]', report)
        paths = []
        if interpreter:
            paths.append(interpreter[1].lstrip('/'))
        for name in needed:
            if '/' in name:
                raise ValueError(f'Nonstandard library path in {binary}: {name}')
            if not any((directory / name).is_file() for directory in dirs):
                paths.append('lib/' + name)
        for relative in paths:
            out = target(root, relative)
            if out.exists():
                continue
            lib = subprocess.check_output([ctx.env['CC'], '-print-file-name=' + out.name],
                                          text=True, env=ctx.env).strip()
            if not Path(lib).is_absolute() or not Path(lib).is_file():
                raise ValueError(f'Cannot find {out.name} required by {binary}')
            out.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(lib, out)
            pending.append(out)


def rootfs(ctx):
    dest = ctx.dest
    dest.parent.mkdir(parents=True, exist_ok=True)
    marker = dest.with_name('.' + dest.name + '.buildsys2')
    if marker.is_symlink() or (dest.exists() and any(dest.iterdir()) and not marker.is_file()):
        raise ValueError(f'Refusing unmanaged rootfs {dest}')
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        tree = Path(tmp) / 'rootfs'
        tree.mkdir()
        for name in closure(ctx.data['target_packages'], ctx.packages, runtime=True):
            ipk.install(ctx, ctx.artifacts[name][0], tree)
        overlay(ctx, tree)
        if ctx.data.get('copy_runtime_libraries'):
            runtime_libraries(ctx, tree)
        profile = ctx.data['platforms'][ctx.settings['APP_PLATFORM']]
        for name, link in profile.get('links', {}).items():
            if (tree / name).exists():
                continue
            if (tree / name).parent.joinpath(link).exists():
                new_file(tree, name).symlink_to(link)
        for name in ctx.data.get('required', []):
            path = (tree / name).resolve()
            if tree not in path.parents or not path.exists():
                raise ValueError(f'Missing or unsafe required path: {name}')
        for path in tree.rglob('*'):
            if path.is_symlink() and (tree not in path.resolve().parents or not path.exists()):
                raise ValueError(f'Broken or escaping link: {path.relative_to(tree)}')
        previous = Path(tmp) / 'previous'
        marker.touch()
        if dest.exists():
            dest.rename(previous)
        try:
            tree.rename(dest)
        except OSError:
            if previous.exists():
                previous.rename(dest)
            raise
    print(dest)


def image(ctx):
    output = Path(ctx.settings['IMAGE'])
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        draft = Path(tmp) / 'rootfs.ext4'
        with tempfile.TemporaryFile(dir=tmp) as payload:
            with tarfile.open(fileobj=payload, mode='w') as tar:
                def ownership(member):
                    member.uid = member.gid = 0
                    member.uname = member.gname = 'root'
                    return member
                tar.add(ctx.dest, arcname='.', filter=ownership)
            payload.seek(0)
            subprocess.run([ctx.tools['mkfs'], '-q', '-t', 'ext4', '-F', '-L', 'algae',
                            '-d', '-', draft, f"{int(ctx.data['image_size_mib'])}M"],
                           stdin=payload, check=True)
        subprocess.run([ctx.tools['fsck'], '-fn', draft], check=True)
        draft.replace(output)
    print(output)
