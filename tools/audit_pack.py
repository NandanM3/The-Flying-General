"""Read-only PFH5 index audit; never writes to source packs.

Format reference: RPFM rpfm_lib/src/files/pack/pack_versions/pfh5.rs.
Supports plain PFH5 archives with optional index timestamps. No DB decoding/writing.
"""
import collections
import json
import pathlib
import struct
import sys


def index_pack(path):
    with path.open('rb') as stream:
        magic, flags, dep_count, dep_size, count, index_size, timestamp = struct.unpack('<4s6I', stream.read(28))
        if magic != b'PFH5' or flags & ~0x4F or (flags & 0xF) > 4:
            raise ValueError(f'Unsupported pack header: {magic!r}, {flags}')
        deps = stream.read(dep_size).split(b'\0')
        dependencies = [x.decode('utf-8') for x in deps if x]
        assert len(dependencies) == dep_count
        index = stream.read(index_size)
    pos, offset, entries = 0, 28 + dep_size + index_size, []
    for _ in range(count):
        size = struct.unpack_from('<I', index, pos)[0]
        pos += 4
        if flags & 0x40:
            pos += 4
        compressed = index[pos]
        assert compressed in (0, 1)
        pos += 1
        end = index.index(b'\0', pos)
        name = index[pos:end].decode('utf-8', errors='surrogateescape').replace('\\', '/')
        assert not name.startswith('/') and '..' not in pathlib.PurePosixPath(name).parts
        entries.append(dict(path=name, size=size, compressed=bool(compressed), offset=offset))
        offset += size
        pos = end + 1
    assert pos == len(index), 'Index length mismatch'
    assert offset == path.stat().st_size, 'Payload length mismatch'
    assert len({e['path'].lower() for e in entries}) == len(entries), 'Duplicate paths'
    return dict(pack=str(path), type=flags & 0xF, flags=flags & ~0xF, timestamp=timestamp, dependencies=dependencies, entries=entries)


if __name__ == '__main__':
    pack, output = map(pathlib.Path, sys.argv[1:3])
    result = index_pack(pack)
    output.mkdir(parents=True, exist_ok=True)
    (output / 'pack-index.json').write_text(json.dumps(result, indent=2), encoding='utf-8')
    scripts = []
    with pack.open('rb') as stream:
        for entry in result['entries']:
            name = entry['path']
            if name.endswith('.lua') or name.startswith('notes') or name.endswith('.md'):
                if entry['compressed']:
                    scripts.append(dict(path=name, status='compressed; not extracted'))
                    continue
                if entry['size'] > 8_000_000:
                    continue
                stream.seek(entry['offset'])
                dest = output / 'extracted' / name
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(stream.read(entry['size']))
                scripts.append(dict(path=name, status='extracted'))
    summary = dict(files=len(result['entries']), type=result['type'], dependencies=result['dependencies'],
                   compressed=sum(e['compressed'] for e in result['entries']),
                   categories=dict(collections.Counter(e['path'].split('/')[0] for e in result['entries'])),
                   scripts=scripts)
    (output / 'summary.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
    print(json.dumps({k:v for k,v in summary.items() if k != 'scripts'}, indent=2))
    print(f'Script/notes entries: {len(scripts)}')
