"""Run Lua suites from a clean sandbox per spec. No game files are touched."""
from pathlib import Path
import sys
import tempfile
import shutil
import os

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)
from lupa.lua54 import LuaRuntime

def run(which):
    compiler = LuaRuntime().eval('function(p) assert(loadfile(p, "t")) end')
    files = sorted(Path('src/Scripts').rglob('*.lua'))
    for path in files:
        compiler(path.as_posix())
    print(f'Lua 5.4: {len(files)} files parsed', flush=True)
    suites = sorted(Path('tests').glob('*_spec.lua')) if not which else [Path(p) for p in which]
    if not suites:
        raise SystemExit('No tests.')
    failed = []
    for test in suites:
        with tempfile.TemporaryDirectory(prefix='MoreCleverPals-') as scratch:
            if test.name == 'runtime_spec.lua':
                root = Path(scratch) / 'Mods'
                shutil.copytree('src/Scripts', root / 'MoreCleverPals' / 'Scripts')
                (root / 'shared').mkdir()
                (root / 'DarnMenu' / 'Scripts').mkdir(parents=True)
                (root / 'DarnMenu' / 'Scripts' / 'main.lua').touch()
            lua = LuaRuntime(unpack_returned_tuples=True)
            lua.globals().TEST_TMP = Path(scratch).as_posix() + '/'
            lua.globals().SCRIPTS = 'src/Scripts/'
            try:
                lua.globals().dofile(test.as_posix())
                print('PASS', test.name, flush=True)
            except Exception as ex:
                failed.append(test)
                print('FAIL', test.name, ex, file=sys.stderr, flush=True)
    print(f'{len(suites)-len(failed)}/{len(suites)} suites passed (offline)', flush=True)
    if failed:
        raise SystemExit(1)

if __name__ == '__main__':
    run(sys.argv[1:])
