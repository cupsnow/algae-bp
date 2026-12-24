"""Reusable build actions. All commands run in the package workspace."""
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile


def execute(package, source, work, env, destinations):
    def setting(key):
        return os.environ.get(f'{package}_{key}', '')

    kind = setting('CLASS')
    if kind not in ('make', 'kconfig', 'configure', 'cmake'):
        raise ValueError(f'{package}: unknown class {kind}')
    private = kind in ('make', 'kconfig')
    directory = work / ('src' if private else 'build')
    if directory.exists():
        shutil.rmtree(directory)

    def run(*command, **kwargs):
        subprocess.run(command, cwd=directory, env=env, check=True, close_fds=False, **kwargs)

    make = os.environ['BUILD_MAKE']
    args = shlex.split(setting('CONFIGURE_ARGS'))
    flags = shlex.split(setting('MAKE_ARGS'))
    if private:
        shutil.copytree(source, directory, ignore=shutil.ignore_patterns('.git'))
        if kind == 'kconfig':
            if setting('CONFIG'):
                shutil.copyfile(setting('CONFIG'), directory / '.config')
                run(make, 'oldconfig', input=b'\n' * 4096)
            elif not (directory / '.config').exists():
                run(make, 'defconfig')
    else:
        directory.mkdir()
        if kind == 'configure':
            run(source / 'configure', *args)
        else:
            options = []
            if 'BUILD_SYSROOT' in env:
                root = env['BUILD_SYSROOT']
                options += ['-DCMAKE_INSTALL_PREFIX=/usr', '-DCMAKE_INSTALL_LIBDIR=lib',
                            f'-DCMAKE_PREFIX_PATH={root}/usr']
                if env.get('CROSS_COMPILE'):
                    sdk = subprocess.check_output([env['CC'], '-print-sysroot'], text=True).strip()
                    if not sdk or sdk == '/' or not Path(sdk).is_dir():
                        raise ValueError(f'Invalid cross sysroot: {sdk}')
                    options += ['-DCMAKE_SYSTEM_NAME=Linux', '-DCMAKE_SYSTEM_PROCESSOR=aarch64',
                                f'-DCMAKE_FIND_ROOT_PATH={root};{sdk}',
                                '-DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER',
                                '-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY',
                                '-DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY',
                                '-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY']
            run('cmake', '-G', 'Unix Makefiles', *options, *args, source)
    run(make, *flags, *shlex.split(setting('BUILD_TARGET')))
    if destinations and not (setting('INSTALL_VAR') and setting('INSTALL_TARGET')):
        raise ValueError(f'{package}: install variable and target must be set')
    for dest in destinations:
        dest.mkdir(parents=True, exist_ok=True)
        # Some upstream recipes interpolate the install path without quotes.
        with tempfile.TemporaryDirectory(dir='/tmp') as tmp:
            root = Path(tmp) / 'root'
            root.symlink_to(dest, target_is_directory=True)
            run(make, *flags, f"{setting('INSTALL_VAR')}={root}",
                *shlex.split(setting('INSTALL_TARGET')))
