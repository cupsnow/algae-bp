import json
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import unittest

from buildsys2.config import ROOT, load
from buildsys2.plan import resolve, Step


class PlannerTests(unittest.TestCase):
    def setUp(self):
        _, self.packages, self.data = load(ROOT / 'buildsys2.py', {})

    def test_shared_dependency(self):
        steps = resolve(['dbus_defconfig', 'expat', 'dbus_ipk'], self.packages, self.data)
        stage = Step('expat', 'stage')
        self.assertEqual(steps.count(stage), 1)
        self.assertLess(steps.index(Step('expat', 'ipk')), steps.index(stage))
        self.assertLess(steps.index(stage), steps.index(Step('dbus', 'configure')))

    def test_bad_graph(self):
        from dataclasses import replace
        expat = self.packages.pop('expat')
        with self.assertRaisesRegex(ValueError, 'dbus -> expat'):
            resolve(['dbus'], self.packages, self.data)
        self.packages['expat'] = replace(expat, deps=('dbus',))
        with self.assertRaisesRegex(ValueError, 'dbus -> expat -> dbus'):
            resolve(['dbus_destdep_install'], self.packages, self.data)

    def test_unknown_goal(self):
        with self.assertRaisesRegex(ValueError, 'Unknown goal'):
            resolve(['dbus_bogus'], self.packages, self.data)


class IntegrationTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.out = self.root / 'out'
        self.dest = self.out / 'rootfs'
        self.config = self.root / 'settings.json'
        self.data = runpy.run_path(str(ROOT / 'buildsys2.py'))['CONFIG']
        self.data.update(APP_PLATFORM='ub20', BUILDDIR=str(self.out),
                         target_packages=['app'], host_packages=['hello'],
                         required=['bin/app', 'lib/libsample.so.1', 'etc/hosts'],
                         image_size_mib=16)
        self.data['packages'] = {'hello': self.data['packages']['hello']}
        self.component('libsample', ['lib/libsample.so.1', 'include/sample.h'])
        self.component('helper', ['bin/helper'])
        self.component('app', ['bin/app'], depends=['libsample'], build_deps=['helper'])

    def component(self, name, files, **kwargs):
        src = self.root / name
        src.mkdir()
        lines = ['all:']
        if name == 'app':
            lines.extend(['\ttest -f "$(BUILD_SYSROOT)/include/sample.h"',
                          '\ttest -f "$(BUILD_SYSROOT)/bin/helper"', '\thello > built'])
        else:
            lines.append('\techo sample > built')
        lines += ['install:'] + [f'\tinstall -D built "$(DESTDIR)/{path}"' for path in files]
        (src / 'Makefile').write_text('\n'.join(lines) + '\n')
        self.data['packages'][name] = dict(source=str(src), version='1', **kwargs)

    def invoke(self, *args, wrapper=False, fail=False):
        self.config.write_text(json.dumps(self.data))
        cmd = (['make', '-f', 'Makefile_buildsys2', f'CONFIG={self.config}'] if wrapper else
               [sys.executable, '-m', 'buildsys2', '--config', self.config])
        proc = subprocess.run([*cmd, *args], cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(bool(proc.returncode), fail, proc.stdout + proc.stderr)
        return proc.stdout + proc.stderr if fail else proc.stdout

    def test_plan(self):
        self.assertIn('app stage', self.invoke('-n', 'image'))
        self.assertFalse(self.out.exists())

    def test_image(self):
        self.invoke('dist', wrapper=True)
        self.assertTrue((self.out / 'staging/include/sample.h').exists())
        self.assertTrue((self.out / 'staging/bin/helper').exists())
        self.assertEqual((self.dest / 'bin/app').read_text().strip(), 'Hello from Algae!')
        for rel in ['bin/helper', 'include/sample.h', 'usr/bin/hello']:
            self.assertFalse((self.dest / rel).exists())
        self.assertTrue(list((self.out / 'ipks').glob('libsample-dev_*.ipk')))
        self.assertTrue((self.out / 'images/rootfs.ext4').is_file())
        self.data['required'].append('absent')
        self.assertIn('Missing or unsafe', self.invoke('--from-ipks', 'dist', fail=True))
        self.assertTrue((self.dest / 'bin/app').exists())

    def test_verify_and_recompose(self):
        self.invoke('ipk')
        self.data['files']['etc/hostname'] = 'updated\n'
        self.invoke('--from-ipks', 'rootfs')
        self.assertEqual((self.dest / 'etc/hostname').read_text(), 'updated\n')
        next((self.out / 'ipks').glob('app_*.ipk')).write_bytes(b'broken')
        self.assertIn('verification failed', self.invoke('--from-ipks', 'rootfs', fail=True))

    def test_conflicts(self):
        self.data['files']['bin/app'] = 'conflicting'
        self.assertIn('Conflicting file', self.invoke('rootfs', fail=True))
        self.data['files'] = {'../escape': 'bad'}
        self.assertIn('Invalid target path', self.invoke('--from-ipks', 'rootfs', fail=True))

    def test_protect_work_and_source(self):
        custom = self.root / 'custom'
        custom.mkdir()
        keep = custom / 'keep'
        keep.touch()
        self.assertIn('unmanaged', self.invoke('hello', f'hello_BUILDDIR={custom}', fail=True))
        self.assertTrue(keep.exists())
        self.assertIn('Overlapping', self.invoke('hello', 'hello_BUILDDIR=package/hello', fail=True))
        self.assertIn('Unsafe path', self.invoke('hello_install', 'DESTDIR=/', fail=True))


if __name__ == '__main__':
    unittest.main()
