"""Resolve requested stages and the runtime closure before any writes."""
from dataclasses import dataclass


@dataclass(frozen=True)
class Step:
    name: str
    action: str


def closure(names, packages, runtime=False):
    ordered = {}

    def visit(name, chain):
        if name in chain:
            raise ValueError('Dependency cycle: ' + ' -> '.join((*chain, name)))
        if name not in packages:
            raise ValueError('Unknown dependency: ' + ' -> '.join((*chain, name)))
        if name in ordered:
            return
        pkg = packages[name]
        for dep in pkg.runtime if runtime else pkg.deps:
            visit(dep, (*chain, name))
        ordered[name] = None

    for name in names:
        visit(name, ())
    return list(ordered)


STAGES = ('configure', 'build', 'ipk', 'stage', 'install')
ALIASES = {'defconfig': 'configure', 'destpkg': 'ipk', 'destdep_install': 'install',
           'destpkg_install': 'install', **{s: s for s in STAGES}}


def parse(goal, packages):
    if goal in packages:
        return goal, 'build'
    for suffix in sorted(ALIASES, key=len, reverse=True):
        for sep in ('_', '@'):
            name = goal.removesuffix(sep + suffix)
            if name != goal and name in packages:
                return name, ALIASES[suffix]
    raise ValueError(f'Unknown goal: {goal}')


def resolve(goals, packages, data):
    requests = {}
    output = set()
    targets = data['target_packages']
    for goal in goals:
        if goal in ('dist', 'image', 'rootfs', 'ipk', 'stage'):
            if goal in ('dist', 'image'):
                output.add('image')
            if goal in ('dist', 'image', 'rootfs'):
                output.add('rootfs')
            if not targets:
                raise ValueError('Empty target_packages')
            for name in targets:
                requests.setdefault(name, set()).add('ipk' if goal == 'ipk' else 'stage')
        else:
            name, action = parse(goal, packages)
            requests.setdefault(name, set()).add(action)
    steps = []
    for name in closure(data.get('host_packages', []), packages):
        steps.append(Step(name, 'host'))
    ordered = closure(requests, packages)
    dependencies = {dep for name in ordered for dep in packages[name].deps}
    for name in ordered:
        actions = requests.get(name, set())
        last = max((STAGES.index(a) for a in actions), default=0)
        if name in dependencies:
            last = max(last, STAGES.index('stage'))
        steps.extend(Step(name, action) for action in STAGES[:last + 1])
    for action in ('rootfs', 'image'):
        if action in output:
            steps.append(Step('target', action))
    return steps
