import os
import subprocess


def environment():
    env = os.environ.copy()
    for key in ('BUILD_PACKAGES', 'BUILDDIR', 'BUILDDIR2', 'OUTPUT_DIR', 'PKGDIR', 'PKGDIR2',
                'DESTDIR', 'APP_PLATFORM', 'APP_ATTR', 'CROSS_COMPILE', 'BUILD_SYSROOT'):
        env.pop(key, None)
    platform = os.environ['APP_PLATFORM']
    if not platform:
        return env
    target = os.environ['TARGET_MACHINE']
    if not target:
        raise ValueError(f'Unsupported APP_PLATFORM {platform} or missing toolchain')
    prefix = os.environ['CROSS_COMPILE']
    if target != 'native':
        if not prefix:
            raise ValueError('Empty CROSS_COMPILE')
        if '/' in prefix:
            prefix = os.path.abspath(prefix)
        for key in ('CPATH', 'LIBRARY_PATH', 'C_INCLUDE_PATH', 'CPLUS_INCLUDE_PATH',
                    'PKG_CONFIG_PATH', 'LD_LIBRARY_PATH'):
            env.pop(key, None)
    env['CROSS_COMPILE'] = prefix
    for tool, name in dict(CC='gcc', CXX='g++', AR='ar', RANLIB='ranlib', LD='ld', NM='nm',
                           STRIP='strip', OBJCOPY='objcopy').items():
        env[tool] = prefix + name
    machine = subprocess.check_output([env['CC'], '-dumpmachine'], env=env, text=True).strip()
    if target != 'native' and not machine.startswith(target):
        raise ValueError(f"Incompatible compiler {env['CC']}: {machine}")
    print(f"{platform}/primary {env['CC']} {machine}", flush=True)
    return env
