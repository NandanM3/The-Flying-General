"""Build a separate V0.1.2 diagnostic that tests frontend list ordering.

V0.1 and V0.1.1 remain untouched. This keeps V0.1.1's high-priority DB
fragment and unchanged campaign script, changing only the row's sort_order to
22 so it appears near the original base-game Lu Bu position.
"""
import hashlib
import json

from audit_pack import index_pack
from build_mvp import DB_ROW, DB_VERSION, SCRIPT_PATH, TABLE, build_script, encode_db, find_collisions
from build_probe import ROOT, pack_bytes
from inspect_db import decode, schemas

DB_PATH = 'db/frontend_factions_tables/@fgll_lu_bu_190_early_order'
V012_GUID = 'b7d4ca13-6db0-4b79-9f22-06c394da8a51'
OUTPUT_NAME = 'fgll_190_mvp_v012.pack'
V012_ROW = dict(DB_ROW, sort_order=22)


def build_artifact_v012():
    script = build_script()
    db = encode_db(TABLE, DB_VERSION, [V012_ROW], V012_GUID, True)
    expected = dict(version=DB_VERSION, guid=V012_GUID, flag=True,
                    fields=schemas()[TABLE][DB_VERSION], rows=[V012_ROW])
    if decode(db, schemas()[TABLE]) != expected:
        raise ValueError('V0.1.2 DB round-trip mismatch')
    files = {DB_PATH: db, SCRIPT_PATH: script}
    collisions = find_collisions(files.keys())
    if collisions:
        raise ValueError('Virtual path collision: ' + json.dumps(collisions))
    return files


def main():
    files = build_artifact_v012()
    build = ROOT / 'build/mvp_v012'
    dist = ROOT / 'dist'
    build.mkdir(parents=True, exist_ok=True)
    dist.mkdir(exist_ok=True)
    (build / 'zzzz_fgll_190_mvp.lua').write_bytes(files[SCRIPT_PATH])
    (build / 'fgll_lu_bu_190_early_order').write_bytes(files[DB_PATH])
    output = dist / OUTPUT_NAME
    output.write_bytes(pack_bytes(files))
    indexed = index_pack(output)
    if sorted(e['path'] for e in indexed['entries']) != sorted(files):
        raise ValueError('V0.1.2 pack index does not match virtual paths')
    with output.open('rb') as stream:
        for entry in indexed['entries']:
            stream.seek(entry['offset'])
            if stream.read(entry['size']) != files[entry['path']]:
                raise ValueError('V0.1.2 pack round-trip failed for ' + entry['path'])

    report = {
        'artifact': OUTPUT_NAME,
        'stage': 'V0.1.2 frontend-order diagnostic; runtime untested; not deployed',
        'sha256': hashlib.sha256(output.read_bytes()).hexdigest(),
        'bytes': output.stat().st_size,
        'virtual_paths': sorted(files),
        'db': {
            'path': DB_PATH,
            'table': TABLE,
            'version': DB_VERSION,
            'guid': V012_GUID,
            'row': V012_ROW,
            'difference_from_v011': 'sort_order 22 instead of 201',
        },
        'reused_v01_gameplay_script': True,
        'dlc_ownership_bypassed': False,
        'overrides_190_expanded': [],
        'runtime_tested': False,
        'deployed': False,
    }
    (dist / 'mvp-v012-build.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
