"""Build the layered V0.1 Flying General add-on pack.

Writes only inside ModLab/build, dist and the build report. Never deploys or
touches installed game files, saves or the original probe artifact.
"""
import os
import hashlib
import json
import pathlib
import struct
import sys

from audit_pack import index_pack
from build_probe import ROOT, pack_bytes
from inspect_db import decode, schemas

TABLE = 'frontend_factions_tables'
DB_PATH = 'db/frontend_factions_tables/fgll_lu_bu_190'
SCRIPT_PATH = 'script/campaign/mod/zzzz_fgll_190_mvp.lua'
DB_VERSION = 4
DB_GUID = '5a1f3c2e-1900-4b7a-8c41-0f6e2d9a7b10'
DB_ROW = {
    'faction': '3k_main_faction_lu_bu',
    'active_years_start': 190,
    'active_years_end': 199,
    'sort_order': 201,
    'playstyle': '3k_main_faction_lu_bu',
}
MODULES = [
    ('fgll_config', 'campaigns/flying_general/config.lua'),
    ('fgll_state', 'core/state.lua'),
    ('fgll_character_guard', 'systems/character_guard.lua'),
    ('fgll_diplomacy_reconcile', 'systems/diplomacy_reconcile.lua'),
    ('fgll_landless_survival', 'systems/landless_survival.lua'),
    ('fgll_start_guard', 'systems/start_guard.lua'),
    ('fgll_mvp_adapter', 'adapters/three_kingdoms_mvp.lua'),
]


def encode_string(value, wide=False):
    if not isinstance(value, str):
        raise ValueError('Expected string field value')
    data = value.encode('utf-16-le' if wide else 'utf-8')
    units = len(data) // 2 if wide else len(data)
    if units > 0xFFFF:
        raise ValueError('String field too long')
    return struct.pack('<H', units) + data


def encode_db(table_name, version, rows, guid, flag=True, schema=None):
    definitions = (schema if schema is not None else schemas())[table_name]
    if version not in definitions:
        raise ValueError(f'Unsupported DB version {version} for {table_name}')
    fields = definitions[version]
    expected = [name for name, _ in fields]
    out = bytearray([253, 254, 252, 255])
    out += encode_string(guid, True)
    out += bytes([252, 253, 254, 255])
    out += struct.pack('<i', version)
    out += bytes([1 if flag else 0])
    out += struct.pack('<I', len(rows))
    for row in rows:
        if not isinstance(row, dict) or set(row) != set(expected):
            raise ValueError('DB row fields do not match schema: ' + repr(sorted(row)))
        for name, kind in fields:
            value = row[name]
            if kind == 'StringU8':
                out += encode_string(value, False)
            elif kind == 'StringU16':
                out += encode_string(value, True)
            elif kind in ('OptionalStringU8', 'OptionalStringU16'):
                # None = absent (flag byte 0); any string, even '', is present.
                if value is None:
                    out += bytes([0])
                else:
                    out += bytes([1]) + encode_string(value, kind.endswith('U16'))
            elif kind == 'Boolean':
                if not isinstance(value, bool):
                    raise ValueError(f'Expected boolean for {name}')
                out += bytes([1 if value else 0])
            elif kind in ('I16', 'I32', 'I64', 'F32', 'F64'):
                if isinstance(value, bool) or not isinstance(value, (int, float)):
                    raise ValueError(f'Expected number for {name}')
                fmt = {'I16': '<h', 'I32': '<i', 'I64': '<q', 'F32': '<f', 'F64': '<d'}[kind]
                if kind.startswith('I') and value != int(value):
                    raise ValueError(f'Expected integer for {name}')
                out += struct.pack(fmt, value)
            else:
                raise ValueError('Unsupported DB field type: ' + kind)
    return bytes(out)


def build_script():
    chunks = ['-- Flying General V0.1 layered add-on: generated; edit src/, not this file.\n']
    for name, relative in MODULES:
        source = (ROOT / 'src' / relative).read_text(encoding='utf-8')
        chunks.append(f'local {name} = (function()\n{source}\nend)()\n')
    chunks.append((ROOT / 'src/bootstrap_mvp.lua').read_text(encoding='utf-8'))
    return '\n'.join(chunks).encode('utf-8')


def find_collisions(paths):
    local_root = pathlib.Path(os.environ.get('FGLL_LOCAL_DATA', ROOT))
    if not list((local_root / 'audit/base-indexes').glob('*.pack.json')):
        raise FileNotFoundError('Base pack indexes missing: set FGLL_LOCAL_DATA to original ModLab')
    wanted = {path.lower(): path for path in paths}
    collisions = []

    def scan(index, source):
        for entry in index.get('entries', []):
            key = entry['path'].lower()
            if key in wanted:
                collisions.append(dict(source=source, existing=entry['path'], requested=wanted[key]))

    mod_index = json.loads((local_root / 'audit/190-expanded/pack-index.json').read_text(encoding='utf-8'))
    scan(mod_index, '190_expanded_all_in_one_epic.pack')
    for path in sorted((local_root / 'audit/base-indexes').glob('*.pack.json')):
        index = json.loads(path.read_text(encoding='utf-8'))
        scan(index, path.name[:-len('.pack.json')] + '.pack')
    return collisions


def build_artifact():
    script = build_script()
    db = encode_db(TABLE, DB_VERSION, [DB_ROW], DB_GUID, True)
    decoded = decode(db, schemas()[TABLE])
    expected = dict(version=DB_VERSION, guid=DB_GUID, flag=True,
                    fields=schemas()[TABLE][DB_VERSION], rows=[DB_ROW])
    if decoded != expected:
        raise ValueError('DB round-trip mismatch')
    files = {SCRIPT_PATH: script, DB_PATH: db}
    collisions = find_collisions(files.keys())
    if collisions:
        raise ValueError('Virtual path collision: ' + json.dumps(collisions))
    return files, db


def main():
    files, db = build_artifact()
    build = ROOT / 'build/mvp'
    dist = ROOT / 'dist'
    build.mkdir(parents=True, exist_ok=True)
    dist.mkdir(exist_ok=True)
    (build / 'zzzz_fgll_190_mvp.lua').write_bytes(files[SCRIPT_PATH])
    (build / 'fgll_lu_bu_190').write_bytes(db)
    output = dist / 'fgll_190_mvp.pack'
    output.write_bytes(pack_bytes(files))
    indexed = index_pack(output)
    if sorted(e['path'] for e in indexed['entries']) != sorted(files):
        raise ValueError('Pack index does not match virtual paths')
    with output.open('rb') as stream:
        for entry in indexed['entries']:
            stream.seek(entry['offset'])
            if stream.read(entry['size']) != files[entry['path']]:
                raise ValueError('Pack round-trip failed for ' + entry['path'])
    report = {
        'artifact': output.name,
        'stage': 'layered V0.1 add-on for 190 Expanded; runtime untested; not deployed',
        'sha256': hashlib.sha256(output.read_bytes()).hexdigest(),
        'bytes': output.stat().st_size,
        'virtual_paths': sorted(files),
        'db': {
            'path': DB_PATH,
            'table': TABLE,
            'version': DB_VERSION,
            'guid': DB_GUID,
            'row': DB_ROW,
        },
        'overrides_190_expanded': [],
        'runtime_tested': False,
        'deployed': False,
    }
    (dist / 'mvp-build.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
