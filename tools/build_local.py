"""Build a uniquely named candidate; never installs or overwrites a release.

Builds the current candidate (V0.2.5 opening diagnostic). The previous
V0.2.4 assembly remains available in build_mvp_v024.py for regression work.
"""
import datetime
import hashlib
import json
from lupa.lua51 import LuaRuntime
from audit_pack import index_pack
from build_mvp import find_collisions
from build_mvp_v025 import SCRIPT_PATH, VERSION_LABEL, build_script_v025
from build_probe import ROOT, pack_bytes

script = build_script_v025()
lua = LuaRuntime(unpack_returned_tuples=True)
ok, error = lua.eval('function(s) local f,e=loadstring(s); return f~=nil,e end')(script.decode('utf-8'))
if not ok:
    raise RuntimeError(error)
collisions = find_collisions([SCRIPT_PATH])
if collisions:
    raise RuntimeError('Virtual path collisions: ' + repr(collisions))
stamp = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')
destination = ROOT / 'release' / (f'Flying-General-{VERSION_LABEL}-candidate-' + stamp)
destination.mkdir(parents=True, exist_ok=False)
artifact = destination / 'fgll_190_mvp.pack'
artifact.write_bytes(pack_bytes({SCRIPT_PATH: script}))
entries = index_pack(artifact)['entries']
assert len(entries) == 1 and entries[0]['path'] == SCRIPT_PATH
entry = entries[0]
assert artifact.read_bytes()[entry['offset']:entry['offset'] + entry['size']] == script
report = dict(artifact=artifact.name, version=VERSION_LABEL, script_path=SCRIPT_PATH,
              sha256=hashlib.sha256(artifact.read_bytes()).hexdigest(),
              bytes=artifact.stat().st_size, runtime_verified=False, deployed=False,
              collision_check='against local audit indexes; refresh after game/mod updates')
(destination / 'build-report.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
print(artifact)
print(json.dumps(report, indent=2))
