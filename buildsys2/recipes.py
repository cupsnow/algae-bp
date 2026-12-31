"""Component adapters. The input tree is read-only and commands use argument lists."""
from pathlib import Path
import shutil

from .config import OUTPUT


def make(ctx, pkg, action, dest):
    if action == 'configure':
        shutil.copytree(pkg.source, pkg.work, dirs_exist_ok=True,
                        ignore=shutil.ignore_patterns('.buildsys2', '.git'))
    else:
        ctx.make(pkg, action, dest)


def zlib(ctx, pkg, action, dest):
    if action == 'configure':
        ctx.run(pkg, [pkg.source / 'configure', *pkg.options.get('args', [])],
                prefix='', CROSS_PREFIX=ctx.prefix)
    else:
        ctx.make(pkg, action, dest)


def expat(ctx, pkg, action, dest):
    if action != 'configure':
        return ctx.make(pkg, action, dest)
    source = pkg.source
    if not (source / 'configure').exists():
        source = pkg.work / 'source'
        shutil.copytree(pkg.source, source, ignore=shutil.ignore_patterns('.git'))
        ctx.run(pkg, ['autoreconf', '-fiv'], cwd=source)
    ctx.run(pkg, [source / 'configure', '--host=' + ctx.machine, '--prefix=',
                  '--disable-openssl', '--without-tests', '--without-examples',
                  '--without-xmlwf', '--without-docbook', *pkg.options.get('args', [])])


def busybox(ctx, pkg, action, dest):
    arch = {'aarch64': 'arm64', 'x86_64': 'x86'}.get(ctx.arch, ctx.arch)
    command = [ctx.tools['make'], '-C', pkg.source, f'O={pkg.work}', f'ARCH={arch}',
               'CROSS_COMPILE=' + ctx.prefix, *pkg.options.get('args', [])]
    if action == 'configure':
        if pkg.options.get('config'):
            shutil.copyfile(pkg.options['config'].format_map(ctx.settings), pkg.work / '.config')
            ctx.run(pkg, [*command, 'oldconfig'], stdin=b'\n' * 4096)
        else:
            ctx.run(pkg, [*command, 'defconfig'])
    elif action == 'build':
        ctx.run(pkg, [*command, f'-j{ctx.jobs}'])
    else:
        ctx.run(pkg, [*command, f'CONFIG_PREFIX={dest}', 'install'])


def dbus(ctx, pkg, action, dest):
    bundled = OUTPUT / 'tools/bin/meson'
    meson = ctx.tools.get('meson', str(bundled) if bundled.is_file() else 'meson')
    if action == 'build':
        return ctx.run(pkg, [meson, 'compile', '-j', str(ctx.jobs)])
    if action == 'install':
        return ctx.run(pkg, [meson, 'install', '--no-rebuild', '--destdir', dest])
    args = [meson, 'setup', '--prefix=/', '--libdir=lib', '--wrap-mode=nofallback',
            '-Dmodular_tests=disabled', '-Dinstalled_tests=false', '-Dxml_docs=disabled',
            '-Ddoxygen_docs=disabled', '-Dsystemd=disabled']
    if ctx.prefix:
        cross = pkg.work / 'cross.ini'
        cross.write_text(f"""[binaries]
c = '{ctx.prefix}gcc'
cpp = '{ctx.prefix}g++'
ar = '{ctx.prefix}ar'
strip = '{ctx.prefix}strip'
pkg-config = 'pkg-config'
[host_machine]
system = 'linux'
cpu_family = '{ctx.arch}'
cpu = '{ctx.arch}'
endian = 'little'
[properties]
sys_root = '{ctx.sysroot}'
pkg_config_libdir = '{ctx.env["PKG_CONFIG_LIBDIR"]}'
""")
        args.extend(['--cross-file', cross])
    ctx.run(pkg, [*args, *pkg.options.get('args', []), '.', pkg.source])


RECIPES = {fn.__name__: fn for fn in (make, zlib, expat, busybox, dbus)}
