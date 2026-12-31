"""Build Algae components, stage IPKs and assemble the configured filesystem."""
import argparse
from dataclasses import asdict
import json
import os
from pathlib import Path
import subprocess
import sys
import tarfile

from .config import ROOT, load
from .engine import Build
from .plan import resolve


def run():
    parser = argparse.ArgumentParser(description=__doc__, epilog=(
        'Goals: config, list, manifest, NAME, NAME@configure, NAME@install, '
        'NAME_ipk, ipk, stage, rootfs, image, dist.'))
    parser.add_argument('--config', type=Path, default=ROOT / 'buildsys2.py')
    parser.add_argument('-j', '--jobs', type=int, default=min(os.cpu_count() or 1, 12))
    parser.add_argument('--from-ipks', action='store_true',
                        help='assemble rootfs or image from existing runtime IPKs')
    parser.add_argument('-n', '--plan', action='store_true')
    parser.add_argument('requests', nargs='*', metavar='GOAL|KEY=VALUE')
    args = parser.parse_intermixed_args()
    overrides, goals = {}, []
    for request in args.requests:
        key, sep, value = request.partition('=')
        if sep:
            overrides[key] = value
        else:
            goals.append(key)
    if not goals or goals == ['help']:
        return parser.print_help()
    if args.jobs < 1:
        parser.error('jobs must be positive')
    config = load(overrides.get('CONFIG', args.config), overrides)
    settings, packages, data = config
    if goals == ['list']:
        for pkg in packages.values():
            print(f'{pkg.name:16} {pkg.recipe:12} {" ".join(pkg.deps)}')
        return
    if goals in (['config'], ['manifest']):
        print(json.dumps(dict(settings=settings, project=data,
                              packages=[asdict(p) for p in packages.values()]), default=str, indent=2))
        return
    steps = resolve(goals, packages, data)
    if args.from_ipks:
        if not set(goals) <= {'rootfs', 'image', 'dist'}:
            parser.error('--from-ipks requires rootfs, image or dist')
        steps = [step for step in steps if step.action in ('rootfs', 'image')]
    if args.plan:
        for step in steps:
            print(step.name, step.action)
        return
    Build(config, overrides, args.jobs).execute(steps)


def main():
    try:
        run()
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError, tarfile.TarError) as error:
        sys.exit(f'buildsys2: {error}')


if __name__ == '__main__':
    main()
