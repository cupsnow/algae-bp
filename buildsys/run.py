"""Execute a primary instance under the parent Make jobserver."""
import argparse
import fcntl
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def path(key):
    value = os.environ.get(key, '')
    if not value.strip():
        sys.exit(f"Empty {key}")
    return Path(value).resolve()


def separate(a, b):
    if a == b or a in b.parents or b in a.parents:
        sys.exit(f"Overlapping paths: {a} and {b}")


def validate(args):
    path('BUILDDIR2')
    sources = {p: path(p + '_DIR') for p in args.selected}
    for p in os.environ['BUILD_PACKAGES'].split():
        if p not in sources and os.environ.get(p + '_DIR'):
            sources[p] = path(p + '_DIR')
    work = {p: path(p + '_BUILDDIR') for p in args.selected}
    for p, directory in work.items():
        for source in sources.values():
            separate(directory, source)
        for other, target in work.items():
            if other != p:
                separate(directory, target)
    dest = None
    if args.action:
        dest = path('DESTDIR')
        for directory in (*sources.values(), *work.values()):
            separate(directory, dest)
    return sources[args.package], work[args.package], dest


def build(args):
    platform = os.environ['APP_PLATFORM']
    if platform and platform not in ('ub20', 'bp', 'qemuarm64'):
        sys.exit(f'Unsupported APP_PLATFORM {platform}')
    source, work, dest = validate(args)
    env = os.environ.copy()
    for key in ('BUILD_PACKAGES', 'BUILDDIR', 'BUILDDIR2', 'OUTPUT_DIR', 'PKGDIR', 'PKGDIR2'):
        env.pop(key, None)
    for key in ('DESTDIR', 'APP_PLATFORM', 'APP_ATTR', 'CROSS_COMPILE'):
        env.pop(key, None)
    prefix = ''
    if platform:
        if platform != 'ub20':
            prefix = os.environ['CROSS_COMPILE']
            if not prefix:
                sys.exit('Empty CROSS_COMPILE')
            if '/' in prefix:
                prefix = os.path.abspath(prefix)
            for key in ('CPATH', 'LIBRARY_PATH', 'C_INCLUDE_PATH', 'CPLUS_INCLUDE_PATH',
                        'PKG_CONFIG_PATH', 'LD_LIBRARY_PATH'):
                env.pop(key, None)
            env['PKG_CONFIG_LIBDIR'] = '/dev/null'
        for tool, name in dict(CC='gcc', AR='ar', RANLIB='ranlib', LD='ld', NM='nm',
                               STRIP='strip', OBJCOPY='objcopy').items():
            env[tool] = prefix + name
        machine = subprocess.check_output([env['CC'], '-dumpmachine'], env=env, text=True).strip()
        if prefix and not machine.startswith('aarch64-linux'):
            sys.exit(f"Incompatible compiler {env['CC']}: {machine}")
        print(f"{platform}/primary {env['CC']} {machine}", flush=True)

    if not source.is_dir():
        sys.exit(f"Missing source {source}")
    work.mkdir(parents=True, exist_ok=True)
    # Lock the directory itself. Never clear a pre-existing user directory.
    lock = os.open(work, os.O_DIRECTORY)
    fcntl.flock(lock, fcntl.LOCK_EX)
    marker = work / '.buildsys'
    owner = f"{platform or 'upstream'}/{args.package}"
    if any(work.iterdir()):
        if not marker.is_file() or marker.read_text() != owner:
            sys.exit(f"Workspace conflict for {owner} at {work}")
    else:
        marker.write_text(owner)
    directory = work / ('build' if args.package == 'zlib' else 'src')
    if directory.exists():
        shutil.rmtree(directory)

    def run(*command, **kwargs):
        subprocess.run(command, cwd=directory, env=env, check=True, close_fds=False, **kwargs)

    make = os.environ.get('BUILD_MAKE', 'make')
    if args.package == 'zlib':
        directory.mkdir()
        run(source / 'configure', *(['--prefix=/usr'] if platform else []))
        run(make)
        install = 'DESTDIR'
    else:
        # Dereference source links so generated files cannot write through them.
        shutil.copytree(source, directory, ignore=shutil.ignore_patterns('.git'))
        env['CROSS_COMPILE'] = prefix
        if env.get('busybox_CONFIG'):
            shutil.copyfile(path('busybox_CONFIG'), directory / '.config')
            run(make, 'oldconfig', input=b'\n' * 4096)
        elif not (directory / '.config').exists():
            run(make, 'defconfig')
        run(make)
        install = 'CONFIG_PREFIX'
    if dest:
        dest.mkdir(parents=True, exist_ok=True)
        # Upstream install recipes can expand paths without quoting them.
        with tempfile.TemporaryDirectory(dir='/tmp') as tmp:
            root = Path(tmp) / 'root'
            root.symlink_to(dest, target_is_directory=True)
            run(make, f'{install}={root}', 'install')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('package', choices=['busybox', 'zlib'])
    parser.add_argument('action', nargs='?', choices=['install'])
    parser.add_argument('--selected', action='append', required=True)
    try:
        build(parser.parse_args())
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
    except OSError as error:
        sys.exit(str(error))
