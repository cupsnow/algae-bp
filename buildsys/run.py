"""Build one package under the parent GNU Make jobserver."""
import fcntl
import os
import shutil
import subprocess
import sys

from classes.actions import execute
from core.paths import fresh, instance, validate
from core.toolchain import environment


def stage(package, env):
    root = instance() / 'staging' / package
    deps = os.environ.get(package + '_DEPS', '').split()
    if deps or root.exists():
        fresh(root)
    for dep in deps:
        source = instance() / 'destdir' / dep
        for item in source.rglob('*'):
            target = root / item.relative_to(source)
            if target.is_symlink() or (target.exists() and not (
                    item.is_dir() and not item.is_symlink() and target.is_dir())):
                raise ValueError(f'{package}: dependency conflict at {target}')
        shutil.copytree(source, root, dirs_exist_ok=True, symlinks=True)
    env['BUILD_SYSROOT'] = str(root)
    search = f'{root}/usr/lib/pkgconfig:{root}/usr/share/pkgconfig'
    if env['CROSS_COMPILE'] or deps:
        env.update(PKG_CONFIG_LIBDIR=search, PKG_CONFIG_SYSROOT_DIR=str(root))
    if deps:
        for key, flag in [('CPPFLAGS', '-I' + str(root / 'usr/include')),
                          ('LDFLAGS', '-L' + str(root / 'usr/lib'))]:
            env[key] = (flag + ' ' + env.get(key, '')).strip()


def build(package, install):
    env = environment()
    source, work, dest = validate(package, install)
    if not source.is_dir():
        raise ValueError(f'Missing source {source}')
    work.mkdir(parents=True, exist_ok=True)
    lock = os.open(work, os.O_DIRECTORY)
    fcntl.flock(lock, fcntl.LOCK_EX)
    marker = work / '.buildsys'
    owner = f"{os.environ['APP_PLATFORM'] or 'upstream'}/{package}"
    if any(work.iterdir()):
        if not marker.is_file() or marker.read_text() != owner:
            raise ValueError(f'Workspace conflict for {owner} at {work}')
    else:
        marker.write_text(owner)
    destinations = []
    if os.environ['APP_PLATFORM']:
        stage(package, env)
        if package in os.environ['BUILD_PRIVATE'].split():
            destinations.append(fresh(instance() / 'destdir' / package))
    if dest:
        destinations.append(dest)
    execute(package, source, work, env, destinations)


if __name__ == '__main__':
    try:
        build(sys.argv[1], len(sys.argv) > 2)
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
    except (ValueError, OSError) as error:
        sys.exit(str(error))
