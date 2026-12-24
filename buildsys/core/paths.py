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
    if directory.exists():
        if directory.is_symlink() or not marker.is_file():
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
