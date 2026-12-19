"""Read-only scalar DB decoder using the pinned RPFM 3K schema reference.

Not a general RON parser or DB editor. Unsupported types and incomplete reads fail.
"""
import os
import io
import json
import pathlib
import re
import struct
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]


def schemas(path=None):
    if path is None:
        path = os.environ.get('FGLL_SCHEMA_PATH', ROOT / 'references/schema_frontend_3k.ron')
    text = pathlib.Path(path).read_text(encoding='utf-8')
    result = {}
    for table in re.finditer(r'^        "([^"\n]+_tables)": \[\n(.*?)^        \],', text, re.M | re.S):
        definitions = {}
        for definition in re.finditer(r'^                version: (-?\d+),\n                fields: \[\n(.*?)^                \],', table[2], re.M | re.S):
            fields = re.findall(r'^                        name: "([^"\n]+)",\n                        field_type: ([^,\n]+),', definition[2], re.M)
            if not fields:
                raise ValueError('No fields: ' + table[1])
            definitions[int(definition[1])] = fields
        result[table[1]] = definitions
    return result


class Reader:
    def __init__(self, data, exact=False):
        self.data = data
        self.stream = io.BytesIO(data)
        # exact: an absent optional string decodes to None (re-encodes byte-identically).
        self.exact = exact

    def take(self, size):
        data = self.stream.read(size)
        if len(data) != size:
            raise ValueError('Truncated DB')
        return data

    def number(self, fmt):
        return struct.unpack('<' + fmt, self.take(struct.calcsize('<' + fmt)))[0]

    def string(self, wide=False):
        size = self.number('H')
        return self.take(size * (2 if wide else 1)).decode('utf-16-le' if wide else 'utf-8')

    def field(self, kind):
        if kind in ('StringU8', 'StringU16'):
            return self.string(kind == 'StringU16')
        if kind == 'Boolean':
            val = self.number('B')
            if val not in (0, 1):
                raise ValueError('Invalid boolean')
            return bool(val)
        if kind in ('I16', 'I32', 'I64', 'F32', 'F64'):
            return self.number({'I16': 'h', 'I32': 'i', 'I64': 'q', 'F32': 'f', 'F64': 'd'}[kind])
        if kind in ('OptionalStringU8', 'OptionalStringU16'):
            if self.field('Boolean'):
                return self.string(kind.endswith('U16'))
            return None if self.exact else ''
        raise ValueError('Unsupported field type ' + kind)


def decode(data, definitions, exact=False):
    r = Reader(data, exact)
    guid, version = None, 0
    if data.startswith(bytes([253, 254, 252, 255])):
        r.take(4)
        guid = r.string(True)
    pos = r.stream.tell()
    if data[pos:pos + 4] == bytes([252, 253, 254, 255]):
        r.take(4)
        version = r.number('i')
    flag = r.field('Boolean')
    count = r.number('I')
    fields = definitions[version]
    rows = [{name: r.field(kind) for name, kind in fields} for _ in range(count)]
    if r.stream.tell() != len(data):
        raise ValueError(f'DB trailing bytes: {len(data) - r.stream.tell()}')
    return dict(version=version, guid=guid, flag=flag, fields=fields, rows=rows)


def main():
    requested = set(sys.argv[1:])
    schema = schemas()
    index = json.loads((ROOT / 'audit/190-expanded/pack-index.json').read_text(encoding='utf-8'))
    output = ROOT / 'audit/190-expanded/db'
    output.mkdir(parents=True, exist_ok=True)
    summary = []
    with (ROOT / 'working/190_expanded_all_in_one_epic.pack').open('rb') as stream:
        for entry in index['entries']:
            parts = entry['path'].split('/')
            if len(parts) != 3 or parts[0] != 'db' or parts[1] not in requested:
                continue
            if entry['compressed']:
                raise ValueError('Compressed DB unsupported')
            if parts[1] not in schema:
                print('skip (no schema):', entry['path'])
                continue
            stream.seek(entry['offset'])
            data = stream.read(entry['size'])
            try:
                result = decode(data, schema[parts[1]])
            except Exception as exc:
                print('skip (decode failed):', entry['path'], exc)
                continue
            destination = output / parts[1] / (parts[2] + '.json')
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_text(json.dumps(result, indent=2, ensure_ascii=True), encoding='utf-8')
            summary.append(dict(path=entry['path'], rows=len(result['rows']), version=result['version']))
    (output / 'decode-summary.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
    print(json.dumps(summary, indent=2))


if __name__ == '__main__':
    main()
