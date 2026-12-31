"""Execute Python recipes with separate host and target environments."""
from dataclasses import replace
import fcntl
import os
from pathlib import Path
import platform
import shlex
import shutil
import subprocess
import tempfile

from . import ipk
from .config import ROOT
from .plan import closure
from .recipes import RECIPES


def separate(a, b):
    if a == b or a in b.parents or b in a.parents:
        raise ValueError(f'Overlapping paths: {a} and {b}')


def fresh(path, owner):
    marker = path / '.buildsys2'
    if path.is_symlink() or marker.is_symlink():
        raise ValueError(f'Unsafe symlink: {path}')
    if path.exists() and any(path.iterdir()):
        if not marker.is_file() or marker.read_text() != owner:
            raise ValueError(f'Refusing unmanaged workspace {path}')
        shutil.rmtree(path)
    path.mkdir(parents=True, exist_ok=True)
    marker.write_text(owner)


class Build:
    def __init__(self, config, overrides, jobs):
        self.settings, self.packages, self.data = config
        self.jobs = jobs
        self.verbose = overrides.get('V') == '1'
        self.tools = self.settings['host_tools']
        self.base = Path(self.settings['BUILDDIR'])
        self.host = self.base / 'host'
        self.dest = Path(self.settings['DESTDIR'])
        self.staging = Path(self.settings['BUILD_SYSROOT'])
        self.artifacts = {}

    def environment(self, native):
        self.prefix = '' if native else self.settings['CROSS_COMPILE']
        self.arch = platform.machine() if native else self.settings['APP_BUILD']
        self.sysroot = self.host if native else self.staging
        self.env = os.environ.copy()
        for key in ('MAKEFLAGS', 'MFLAGS', 'MAKELEVEL', 'MAKEOVERRIDES', 'DESTDIR',
                    'CROSS_COMPILE', 'PKG_CONFIG_PATH', 'CPATH', 'LIBRARY_PATH',
                    'C_INCLUDE_PATH', 'CPLUS_INCLUDE_PATH', 'LD_LIBRARY_PATH'):
            self.env.pop(key, None)
        self.env['PATH'] = f'{self.host}/bin:{self.host}/usr/bin:' + self.env['PATH']
        for tool, name in dict(CC='gcc', CXX='g++', AR='ar', LD='ld', NM='nm',
                               RANLIB='ranlib', STRIP='strip').items():
            self.env[tool] = self.prefix + name
        self.machine = subprocess.check_output([self.env['CC'], '-dumpmachine'],
                                               env=self.env, text=True).strip()
        if self.machine.split('-')[0] != self.arch:
            raise ValueError(f'{self.arch} requested but compiler targets {self.machine}')
        libs = [self.sysroot / sub for sub in ('lib', 'usr/lib', 'lib64', 'usr/lib64')]
        self.env.update(BUILD_SYSROOT=str(self.sysroot),
                        PKG_CONFIG_SYSROOT_DIR=str(self.sysroot),
                        PKG_CONFIG_LIBDIR=':'.join(str(p / 'pkgconfig') for p in libs),
                        CPPFLAGS=f'-I{self.sysroot}/include -I{self.sysroot}/usr/include',
                        LDFLAGS=' '.join(f'-L{p} -Wl,-rpath-link={p}' for p in libs))

    def run(self, pkg, args, cwd=None, stdin=None, **extra):
        if self.verbose:
            print('+', shlex.join(map(str, args)), flush=True)
        subprocess.run(args, check=True, cwd=cwd or pkg.work, input=stdin,
                       env={**self.env, **pkg.options.get('env', {}), **extra})

    def make(self, pkg, action, dest):
        args = [f'-j{self.jobs}'] if action == 'build' else [f'DESTDIR={dest}', 'install']
        self.run(pkg, [self.tools['make'], *pkg.options.get('make_args', []), *args])

    def validate(self, steps):
        names = {s.name for s in steps if s.action not in ('rootfs', 'image')}
        paths = [self.host, self.staging, self.dest, Path(self.settings['IPK_DIR']),
                 Path(self.settings['IMAGE']), self.base / 'host-work']
        for name in names:
            pkg = self.packages[name]
            if not pkg.source.is_dir() or pkg.recipe not in RECIPES:
                raise ValueError(f'{name}: check source {pkg.source} and recipe {pkg.recipe}')
            paths.append(pkg.work)
        for i, path in enumerate(paths):
            if path == ROOT or path in ROOT.parents or path == self.base or path in self.base.parents:
                raise ValueError(f'Unsafe path: {path}')
            for other in paths[:i]:
                separate(path, other)
            for pkg in self.packages.values():
                separate(path, pkg.source)
        for pkg in self.packages.values():
            separate(self.base, pkg.source)

    def execute(self, steps):
        self.validate(steps)
        self.base.mkdir(parents=True, exist_ok=True)
        with (self.base / '.lock').open('a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            if steps[0].action == 'rootfs':
                for name in closure(self.data['target_packages'], self.packages, runtime=True):
                    pkg = self.packages[name]
                    filename = f"{name}_{pkg.version}-{pkg.release}_{self.settings['APP_BUILD']}.ipk"
                    self.artifacts[name] = [Path(self.settings['IPK_DIR']) / filename]
            else:
                fresh(self.host, 'host')
                fresh(self.staging, 'staging')
            if any(step.action == 'host' for step in steps):
                self.environment(True)
                for step in steps:
                    if step.action == 'host':
                        self.build_host(self.packages[step.name])
            self.environment(False)
            for step in steps:
                if step.action == 'host':
                    continue
                print(f'[{self.arch}] {step.name} {step.action}', flush=True)
                if step.action in ('rootfs', 'image'):
                    from . import image
                    getattr(image, step.action)(self)
                else:
                    self.execute_step(self.packages[step.name], step.action)

    def build_host(self, pkg):
        print(f'[host] {pkg.name}', flush=True)
        pkg = replace(pkg, work=self.base / 'host-work' / pkg.name)
        fresh(pkg.work, 'host-' + pkg.name)
        for action in ('configure', 'build', 'install'):
            RECIPES[pkg.recipe](self, pkg, action, self.host if action == 'install' else None)

    def execute_step(self, pkg, action):
        recipe = RECIPES[pkg.recipe]
        if action == 'configure':
            fresh(pkg.work, pkg.name)
        if action in ('configure', 'build'):
            recipe(self, pkg, action, None)
        elif action == 'ipk':
            with tempfile.TemporaryDirectory(dir=self.base) as tmp:
                payload = Path(tmp) / 'payload'
                payload.mkdir()
                recipe(self, pkg, 'install', payload)
                self.artifacts[pkg.name] = ipk.package(self, pkg, payload)
        elif action == 'stage':
            for artifact in self.artifacts[pkg.name]:
                ipk.install(self, artifact, self.staging)
        elif action == 'install':
            ipk.install(self, self.artifacts[pkg.name][0], self.dest, replace=True)
