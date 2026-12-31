"""Load a trusted Python dictionary or its JSON equivalent."""
from dataclasses import dataclass
import json
from pathlib import Path
import platform
import re
import runpy

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'buildsys2-out'
PATHS = ('PKGDIR', 'PKGDIR2', 'BUILDDIR', 'BUILDDIR2', 'BUILD_SYSROOT', 'IPK_DIR', 'DESTDIR', 'IMAGE')


@dataclass(frozen=True)
class Package:
    name: str
    source: Path
    work: Path
    deps: tuple[str, ...]
    recipe: str
    version: str
    release: str
    runtime: tuple[str, ...]
    options: dict


def load(filename, overrides):
    file = Path(filename).resolve()
    data = (json.loads(file.read_text()) if file.suffix == '.json'
            else runpy.run_path(str(file))['CONFIG'])
    target = overrides.get('APP_PLATFORM', data['APP_PLATFORM'])
    if target not in data['platforms']:
        raise ValueError(f'Unknown platform {target!r}')
    profile = data['platforms'][target]
    settings = dict(PROJDIR=str(ROOT), CONFIGDIR=str(file.parent), APP_PLATFORM=target)
    for key in PATHS:
        raw = str(overrides.get(key, data[key]))
        if not raw.strip():
            raise ValueError(f'Empty {key}')
        settings[key] = str(Path(raw.format_map(settings)).resolve())
    prefix = overrides.get('CROSS_COMPILE', profile['CROSS_COMPILE']).format_map(settings)
    settings['CROSS_COMPILE'] = prefix
    settings['APP_BUILD'] = platform.machine() if profile['arch'] == 'native' else profile['arch']
    settings['host_tools'] = {k: v.format_map(settings) for k, v in data['host_tools'].items()}
    packages = {}
    for name, spec in data['packages'].items():
        if not re.fullmatch('[a-z0-9][a-z0-9+.-]*', name) or name.endswith('-dev'):
            raise ValueError(f'Invalid package name: {name}')
        version, release = str(spec['version']), str(spec.get('release', 1))
        if not all(re.fullmatch('[a-zA-Z0-9.+~-]+', x) for x in (version, release)):
            raise ValueError(f'Invalid version for {name}')
        source = overrides.get(name + '_DIR', spec['source'])
        work = overrides.get(name + '_BUILDDIR', '{BUILDDIR2}/' + name)
        if not source or not work:
            raise ValueError(f'Empty source or work path for {name}')
        runtime = tuple(spec.get('depends', []))
        deps = tuple(dict.fromkeys((*runtime, *spec.get('build_deps', []))))
        packages[name] = Package(name, Path(source.format_map(settings)).resolve(),
                                 Path(work.format_map(settings)).resolve(), deps,
                                 spec.get('recipe', 'make'), version, release, runtime, spec)
    return settings, packages, data
