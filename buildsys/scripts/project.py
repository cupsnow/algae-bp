"""Read the selected project at Make parse time and publish after all installs."""
import json
import os
from pathlib import Path
import platform
import re
import shutil
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from buildsys.core.paths import instance, path, separate
from buildsys.images.rootfs import assemble
from buildsys.packaging.ipk import package


def publish(project):
    base = path('OUTPUT_DIR') / os.environ['APP_PLATFORM']
    roots = {name: instance() / 'destdir' / name for name in project['packages']}
    for name in os.environ['BUILD_PACKAGES'].split():
        separate(base.resolve(), path(name + '_DIR'))
    for root in roots.values():
        separate(base.resolve(), root.resolve())
    base.mkdir(parents=True, exist_ok=True)
    generation = Path(tempfile.mkdtemp(prefix='.generation-', dir=base))
    try:
        packages = generation / 'packages' / 'primary'
        packages.mkdir(parents=True)
        arch = platform.machine() if os.environ['TARGET_MACHINE'] == 'native' else 'aarch64'
        for name, spec in project['packages'].items():
            package(roots[name], packages, name, spec, arch)
        if 'rootfs' in project:
            assemble(roots, generation / 'rootfs', project['rootfs'].get('required', []))
        # Switch both views together only after every check has passed.
        link = generation / '.link'
        link.symlink_to(generation.name, target_is_directory=True)
        link.replace(base / 'current')
    except Exception:
        shutil.rmtree(generation)
        raise
    print(base / 'current')


def main():
    project = json.loads(Path(sys.argv[1]).read_text())
    packages = project['packages']
    if not isinstance(packages, dict) or not packages:
        raise ValueError('Expected a nonempty packages object')
    for name, spec in packages.items():
        if not re.fullmatch('[a-z0-9][a-z0-9+.-]*', name):
            raise ValueError(f'Invalid package name: {name}')
        for value in (spec['version'], spec.get('release', 1)):
            if not re.fullmatch('[A-Za-z0-9.+~-]+', str(value)):
                raise ValueError(f'Invalid version or release for {name}')
        for dep in spec.get('depends', []):
            if dep not in packages:
                raise ValueError(f'{name} requires unselected package {dep}')
    if '--publish' in sys.argv:
        publish(project)
    else:
        print(*packages)


if __name__ == '__main__':
    try:
        main()
    except (ValueError, KeyError, TypeError, OSError) as error:
        sys.exit(f'Project error: {error}')
