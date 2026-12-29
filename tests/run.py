"""Compile and exercise the packaged Luau with a deterministic VISE boundary."""
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

root = Path(__file__).resolve().parents[1]
tools = Path(sys.argv[1]).resolve()
def run(program,*args):
    subprocess.run([str(tools/program),*args],cwd=root,check=True)

scripts = Path(sys.argv[2]).resolve() if len(sys.argv)>2 else root/'vise'
entry = scripts/'vicestreets.luau'
libs = sorted((scripts/'lib').glob('*.luau'))
run('luau-compile','--null',entry,*libs)
run('luau','tests/corners.luau')
# The CLI requires relative imports. Give the unmodified entry point a
# script-local module registry just like the VISE scripts/lib loader.
def read(path):
    return path.read_text(encoding='utf-8-sig')
modules = ''.join(f'modules["{f.stem}"] = (function()\n{read(f)}\nend)()\n' for f in libs)
# Optionally exercise the published 0.9.10 or 1.2.1 PhoneComms helper itself.
# The helper is supplied locally by the tester, never distributed with the mod.
if len(sys.argv)>3:
    from hashlib import sha256
    helper = (Path(sys.argv[3])/'scripts/lib/phone_comms.luau').read_bytes().replace(b'\r\n',b'\n')
    if sha256(helper).hexdigest() not in {
        '843f04a13a14cce2f59d864b6f6c7dfc2521ad511a81316375e1858bf880796b',
        '26d9898e08c9e30b056e9644c61b832889c0a9945ea0b4e3420c76b937f1cd5a',
    }:
        raise ValueError('expected VISE v0.9.10 or v1.2.1 phone_comms.luau')
    modules='modules.phone_comms = (function()\n'+helper.decode('utf8')+'\nend)()\n'+modules
suite = read(root/'tests/adapter.luau')
assert suite.count('-- LOAD ENTRY') == 1
with TemporaryDirectory() as tmp:
    file = Path(tmp)/'adapter.luau'
    normal = suite.replace('-- LOAD ENTRY',modules+'\ndo\n'+read(entry)+'\nend')
    file.write_text(normal, encoding='utf8')
    run('luau',file)
    if 'development = false,' in modules:
        # Exercise the developer variant without changing the working tree.
        dev = file.read_text(encoding='utf8').replace('development = false,','development = true,',1)
        file.write_text(dev,encoding='utf8')
        run('luau',file)
        # Simulate an owner-provided local setting only in the temporary test.
        for variant in (normal,dev):
            configured=variant.replace('password=nil,','password=string.rep(tostring(math.random(1,9)),5),',1)
            file.write_text(configured,encoding='utf8')
            run('luau',file)
    if len(sys.argv)>3:
        # Pin the SDK sources before running them against the mock host.
        hashes={
            'prompt_helpers':'24dc23dafe46f258dd5efa1be0bb61b5ae20fc8e0819e971da5379c4932b3c62',
            'game_ui_native':'3625f85b09b23ce6038ae7e80116815f944297e543f7083159678051ca9440ae',
            'game_ui':'8526bc7e8a8c64756c4b2c4a1ac28628f993c26d57297504e8d9390ddf2d46ed',
        }
        sources={}
        for name,digest in hashes.items():
            source=(Path(sys.argv[3])/'scripts/lib'/f'{name}.luau').read_bytes().replace(b'\r\n',b'\n')
            if sha256(source).hexdigest()!=digest:
                raise ValueError(f'expected VISE v0.9.10 or v1.2.1 {name}.luau')
            sources[name]=source.decode('utf8')
        for name in ('streets','streets_contact','streets_launcher','streets_phone'):
            sources[name]=read(scripts/'lib'/f'{name}.luau')
        code=''.join(f'registry["{name}"] = (function()\n{source}\nend)()\n' for name,source in sources.items())
        file.write_text(read(root/'tests/vise.luau').replace('-- INSERT SDK',code),encoding='utf8')
        run('luau',file)
