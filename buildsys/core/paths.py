import os
from pathlib import Path
import shutil


def path(key):
    value = os.environ.get(key, '')
    if not value.strip():
        raise ValueError(f'Empty {key}')
    return Path(value).resolve()


def separate(a, b):
    if a == b or a in b.parents or b in a.parents:
        raise ValueError(f'Overlapping paths: {a} and {b}')


def instance():
    return path('BUILDDIR') / os.environ['APP_PLATFORM'] / 'primary'


def fresh(directory):
    """Replace a builder-owned directory, refusing unmanaged trees."""
    marker = directory.with_name('.' + directory.name + '.buildsys')
    if marker.is_symlink() or directory.is_symlink():
        raise ValueError(f'Unsafe directory or marker: {directory}')
    if directory.exists():
        if not marker.is_file():
            raise ValueError(f'Unmanaged directory: {directory}')
        shutil.rmtree(directory)
    directory.mkdir(parents=True)
    marker.touch()
    return directory


def validate(package, install):
    path('BUILDDIR2')
    selected = os.environ['BUILD_SELECTED'].split()
    sources = {p: path(p + '_DIR') for p in os.environ['BUILD_PACKAGES'].split()
               if p in selected or os.environ.get(p + '_DIR')}
    work = {p: path(p + '_BUILDDIR') for p in selected}
    writers = list(work.values())
    if os.environ['APP_PLATFORM']:
        for p in selected:
            for stage in ('staging', 'destdir'):
                writers.append((instance() / stage / p).resolve())
    dest = path('DESTDIR') if install else None
    if dest:
        writers.append(dest)
    for i, directory in enumerate(writers):
        for other in [*sources.values(), *writers[:i]]:
            separate(directory, other)
    return sources[package], work[package], dest


def claim(package, clean):
    work = path(package + '_BUILDDIR')
    marker = work / '.buildsys'
    owner = f"{os.environ['APP_PLATFORM'] or 'upstream'}/{package}"
    if marker.is_symlink() or (any(work.iterdir()) and
            (not marker.is_file() or marker.read_text() != owner)):
        raise ValueError(f'Workspace conflict for {owner} at {work}')
    if not clean:
        marker.write_text(owner)


def check_merge(source, root):
    for item in source.rglob('*'):
        target = root / item.relative_to(source)
        if target.is_symlink() or (target.exists() and not (
                item.is_dir() and not item.is_symlink() and target.is_dir())):
            raise ValueError(f'Dependency conflict at {target}')


if __name__ == '__main__':
    import sys
    action, name, *args = sys.argv[1:]
    try:
        if action == 'validate':
            source, _, _ = validate(name, bool(args))
            if not source.is_dir():
                raise ValueError(f'Missing source {source}')
        elif action == 'claim':
            claim(name, bool(args))
        elif action == 'fresh':
            fresh(instance() / name / args[0])
        elif action == 'check-merge':
            check_merge(Path(name), Path(args[0]))
        else:
            raise ValueError(f'Unknown path check {action}')
    except (ValueError, OSError) as error:
        sys.exit(str(error))
