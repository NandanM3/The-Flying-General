"""Build the query-only prototype. Never writes outside ModLab/build or dist."""
import hashlib
import json
import pathlib
import struct
from audit_pack import index_pack

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODULES = [
    ('fgll_config', 'campaigns/flying_general/config.lua'),
    ('fgll_landless_start', 'systems/landless_start.lua'),
    ('fgll_probe_adapter', 'adapters/three_kingdoms_probe.lua'),
]
PACK_PATH = 'script/campaign/mod/zzzz_fgll_probe.lua'


def build_script():
    chunks = ['-- Flying General diagnostic prototype: generated; edit src/, not this file.\n']
    for name, relative in MODULES:
        source = (ROOT / 'src' / relative).read_text(encoding='utf-8')
        chunks.append(f'local {name} = (function()\n{source}\nend)()\n')
    chunks.append((ROOT / 'src/bootstrap_probe.lua').read_text(encoding='utf-8'))
    return '\n'.join(chunks).encode('utf-8')


def pack_bytes(files):
    # PFH5 type Mod, uncompressed, deterministic timestamp, no hard dependencies.
    # The script checks the campaign and only queries the running environment.
    ordered = sorted(files.items(), key=lambda entry: entry[0].lower())
    if len({name.lower() for name, _ in ordered}) != len(ordered):
        raise ValueError('Duplicate virtual path')
    index = bytearray()
    for name, data in ordered:
        path = pathlib.PurePosixPath(name)
        if path.is_absolute() or '..' in path.parts or '\x00' in name:
            raise ValueError('Unsafe virtual path')
        index += struct.pack('<IB', len(data), 0)
        index += name.replace('/', '\\').encode('utf-8') + b'\0'
    return struct.pack('<4s6I', b'PFH5', 3, 0, 0, len(ordered), len(index), 0) + index + b''.join(data for _, data in ordered)


def main():
    script = build_script()
    original_index = json.loads((ROOT / 'audit/190-expanded/pack-index.json').read_text(encoding='utf-8'))
    if PACK_PATH.lower() in {e['path'].lower() for e in original_index['entries']}:
        raise ValueError('Probe would override existing mod content')
    build = ROOT / 'build/probe'
    dist = ROOT / 'dist'
    build.mkdir(parents=True, exist_ok=True)
    dist.mkdir(exist_ok=True)
    (build / 'zzzz_fgll_probe.lua').write_bytes(script)
    output = dist / 'fgll_190_probe.pack'
    output.write_bytes(pack_bytes({PACK_PATH: script}))
    decoded = index_pack(output)
    with output.open('rb') as stream:
        entry = decoded['entries'][0]
        stream.seek(entry['offset'])
        if stream.read(entry['size']) != script:
            raise ValueError('Pack round trip failed')
    report = {
        'artifact': output.name, 'stage': 'query-only diagnostic, not playable custom campaign',
        'sha256': hashlib.sha256(output.read_bytes()).hexdigest(), 'bytes': output.stat().st_size,
        'virtual_paths': [PACK_PATH], 'overrides_190_expanded': [],
        'runtime_tested': False, 'deployed': False,
    }
    (dist / 'probe-build.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
