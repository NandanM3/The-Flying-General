"""Build the separate V0.1.1 frontend-priority diagnostic package.

V0.1 remains untouched. This package reuses its generated campaign script and
changes only the frontend_factions_tables fragment filename so the row has
higher table priority than the base data__ fragment. It does not bypass DLC.
"""
import hashlib
import json

from audit_pack import index_pack
from build_mvp import DB_ROW, DB_VERSION, SCRIPT_PATH, TABLE, build_script, encode_db, find_collisions
from build_probe import ROOT, pack_bytes
from inspect_db import decode, schemas

DB_PATH = 'db/frontend_factions_tables/@fgll_lu_bu_190_override'
V011_GUID = '6f8be791-3a4b-4d35-a842-192c7dca7301'
OUTPUT_NAME = 'fgll_190_mvp_v011.pack'


def build_artifact_v011():
    script = build_script()
    db = encode_db(TABLE, DB_VERSION, [DB_ROW], V011_GUID, True)
    expected = dict(version=DB_VERSION, guid=V011_GUID, flag=True,
                    fields=schemas()[TABLE][DB_VERSION], rows=[DB_ROW])
    if decode(db, schemas()[TABLE]) != expected:
        raise ValueError('V0.1.1 DB round-trip mismatch')
    files = {DB_PATH: db, SCRIPT_PATH: script}
    collisions = find_collisions(files.keys())
    if collisions:
        raise ValueError('Virtual path collision: ' + json.dumps(collisions))
    return files


def main():
    files = build_artifact_v011()
    build = ROOT / 'build/mvp_v011'
    dist = ROOT / 'dist'
    build.mkdir(parents=True, exist_ok=True)
    dist.mkdir(exist_ok=True)
    (build / 'zzzz_fgll_190_mvp.lua').write_bytes(files[SCRIPT_PATH])
    (build / 'fgll_lu_bu_190_override').write_bytes(files[DB_PATH])
    output = dist / OUTPUT_NAME
    output.write_bytes(pack_bytes(files))
    indexed = index_pack(output)
    if sorted(e['path'] for e in indexed['entries']) != sorted(files):
        raise ValueError('V0.1.1 pack index does not match virtual paths')
    with output.open('rb') as stream:
        for entry in indexed['entries']:
            stream.seek(entry['offset'])
            if stream.read(entry['size']) != files[entry['path']]:
                raise ValueError('V0.1.1 pack round-trip failed for ' + entry['path'])

    report = {
        'artifact': OUTPUT_NAME,
        'stage': 'V0.1.1 frontend-priority diagnostic; runtime untested; not deployed',
        'sha256': hashlib.sha256(output.read_bytes()).hexdigest(),
        'bytes': output.stat().st_size,
        'virtual_paths': sorted(files),
        'db': {
            'path': DB_PATH,
            'table': TABLE,
            'version': DB_VERSION,
            'guid': V011_GUID,
            'row': DB_ROW,
            'priority_note': 'The @-prefixed fragment sorts before the base data__ fragment under documented Total War DB-fragment precedence.',
        },
        'reused_v01_gameplay_script': True,
        'dlc_ownership_bypassed': False,
        'overrides_190_expanded': [],
        'runtime_tested': False,
        'deployed': False,
    }
    (dist / 'mvp-v011-build.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
