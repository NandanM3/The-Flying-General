"""Read-only access to installed game/mod packs for local evidence checks.

Runs on the gaming PC. Never writes to, copies or installs pack files: packs
are re-indexed fresh (tools/audit_pack.py validates header, index and payload
length) and only the requested entries are read. Output labels use pack file
names, never absolute paths.

Pack discovery, first match wins:
  * FGLL_GAME_DATA: a directory whose *.pack files are the base game packs;
    packs whose PFH5 header says mod (3) or movie (4) are skipped there, so an
    installed fgll_190_mvp.pack or 190E pack is never read as base data;
  * otherwise the 'pack' paths recorded in FGLL_LOCAL_DATA/audit/base-indexes/*.pack.json.
The 190 Expanded pack: FGLL_190E_PACK, else FGLL_LOCAL_DATA/working/190_expanded_all_in_one_epic.pack.

Row precedence (approximation, reported, never relied on silently): mod packs
before base packs; inside one pack, table fragments in ascending path order;
the first row with a key wins (RPFM fragment guidance, references/VERIFIED_API.md).

Localisation (.loc) wire format (RPFM, MIT): u16 BOM 0xFEFF, b'LOC', u8 0,
i32 version, u32 count, then per entry key (u16 length + UTF-16LE), text
(same), tooltip (u8 boolean). The decoder is strict and fails on trailing bytes.
"""
import json
import os
import pathlib
import struct

from audit_pack import index_pack
from inspect_db import decode

ROOT = pathlib.Path(__file__).resolve().parents[1]
SUBSET_SCHEMA = ROOT / 'references/schema_subset_3k.ron'
LOC_MAGIC = b'\xff\xfeLOC\x00'


# ---------------------------------------------------------------- loc codec

def _string16(data, pos):
    if pos + 2 > len(data):
        raise ValueError('Truncated loc string length')
    size = struct.unpack_from('<H', data, pos)[0]
    end = pos + 2 + size * 2
    if end > len(data):
        raise ValueError('Truncated loc string')
    return data[pos + 2:end].decode('utf-16-le'), end


def decode_loc(data):
    if not data.startswith(LOC_MAGIC) or len(data) < 14:
        raise ValueError('Not a loc file: header ' + data[:14].hex())
    version, count = struct.unpack_from('<iI', data, 6)
    pos, entries = 14, []
    for _ in range(count):
        key, pos = _string16(data, pos)
        text, pos = _string16(data, pos)
        if pos >= len(data):
            raise ValueError('Truncated loc tooltip flag')
        flag = data[pos]
        if flag not in (0, 1):
            raise ValueError('Invalid loc tooltip flag')
        pos += 1
        entries.append((key, text, bool(flag)))
    if pos != len(data):
        raise ValueError(f'Loc trailing bytes: {len(data) - pos}')
    return dict(version=version, entries=entries)


def encode_loc(entries, version=1):
    out = bytearray(LOC_MAGIC) + struct.pack('<iI', version, len(entries))
    seen = set()
    for key, text, tooltip in entries:
        if not isinstance(key, str) or not key or not isinstance(text, str):
            raise ValueError('Loc entry needs a non-empty key and a text string')
        if key in seen:
            raise ValueError('Duplicate loc key: ' + key)
        seen.add(key)
        for value in (key, text):
            raw = value.encode('utf-16-le')
            if len(raw) // 2 > 0xFFFF:
                raise ValueError('Loc string too long: ' + key)
            out += struct.pack('<H', len(raw) // 2) + raw
        out += bytes([1 if tooltip else 0])
    return bytes(out)


# ---------------------------------------------------------------- packs

class Pack:
    def __init__(self, label, path, is_mod):
        self.label = label
        self.path = pathlib.Path(path)
        self.is_mod = is_mod
        self._index = None

    @property
    def entries(self):
        if self._index is None:
            self._index = index_pack(self.path)['entries']
        return self._index

    def read(self, entry):
        if entry['compressed']:
            raise ValueError('compressed entry not supported: ' + entry['path'])
        with self.path.open('rb') as stream:
            stream.seek(entry['offset'])
            data = stream.read(entry['size'])
        if len(data) != entry['size']:
            raise ValueError('short read: ' + entry['path'])
        return data


SKIPPED_PACK_TYPES = {3: 'mod', 4: 'movie'}


def pack_type(path):
    """PFH5 pack type from the header flags (0 boot, 1 release, 2 patch, 3 mod, 4 movie)."""
    with pathlib.Path(path).open('rb') as stream:
        header = stream.read(8)
    if len(header) < 8 or header[:4] != b'PFH5':
        return None
    return struct.unpack_from('<I', header, 4)[0] & 0xF


def discover_packs(environ=None):
    """[(Pack)] with mod packs first, then base packs sorted by file name."""
    environ = os.environ if environ is None else environ
    local = environ.get('FGLL_LOCAL_DATA')
    base = []
    game_dir = environ.get('FGLL_GAME_DATA')
    if game_dir:
        base = [p for p in sorted(pathlib.Path(game_dir).glob('*.pack'))
                if pack_type(p) not in SKIPPED_PACK_TYPES]
    elif local:
        for index in sorted((pathlib.Path(local) / 'audit/base-indexes').glob('*.pack.json')):
            recorded = json.loads(index.read_text(encoding='utf-8')).get('pack')
            if recorded and pathlib.Path(recorded).is_file():
                base.append(pathlib.Path(recorded))
    mods = []
    mod_path = environ.get('FGLL_190E_PACK') or (
        local and str(pathlib.Path(local) / 'working/190_expanded_all_in_one_epic.pack'))
    if mod_path and pathlib.Path(mod_path).is_file():
        mods.append(pathlib.Path(mod_path))
    packs = [Pack(p.name, p, True) for p in mods]
    packs += [Pack(p.name, p, False) for p in sorted(base, key=lambda p: p.name.lower())]
    if not packs:
        raise FileNotFoundError(
            'No packs found: set FGLL_GAME_DATA to the game data folder or FGLL_LOCAL_DATA to the ModLab')
    return packs


class GameData:
    """Table rows and loc entries across packs, decoded with a pinned schema."""

    def __init__(self, packs, schema):
        self.packs = packs
        self.schema = schema
        self._tables = {}
        self._loc = None

    def table_files(self, table):
        prefix = 'db/' + table + '/'
        for pack in self.packs:
            for entry in sorted(pack.entries, key=lambda e: e['path'].lower()):
                if entry['path'].lower().startswith(prefix):
                    yield pack, entry

    def table(self, table):
        """List of fragments: dict(pack, file, version, rows | error)."""
        if table in self._tables:
            return self._tables[table]
        fragments = []
        for pack, entry in self.table_files(table):
            item = dict(pack=pack.label, file=entry['path'], is_mod=pack.is_mod)
            try:
                data = pack.read(entry)
                item['version'] = header_version(data)
                if table not in self.schema:
                    raise ValueError('no schema for table')
                decoded = decode(data, self.schema[table], exact=True)
                item.update(rows=decoded['rows'], guid=decoded['guid'], flag=decoded['flag'],
                            fields=decoded['fields'])
            except KeyError as exc:
                item['error'] = f'unknown version {exc}'
            except Exception as exc:  # reported, never hidden
                item['error'] = str(exc)
            fragments.append(item)
        self._tables[table] = fragments
        return fragments

    def rows(self, table):
        """(row, fragment) for every decoded row in precedence order."""
        for fragment in self.table(table):
            for row in fragment.get('rows', []):
                yield row, fragment

    def find(self, table, **match):
        return [(r, f) for r, f in self.rows(table) if all(r.get(k) == v for k, v in match.items())]

    def loc(self):
        """entries {key: (text, pack_label)} first occurrence wins; errors, files, versions {v: count}."""
        if self._loc is not None:
            return self._loc
        entries, errors, files, versions = {}, [], [], {}
        for pack in self.packs:
            for entry in sorted(pack.entries, key=lambda e: e['path'].lower()):
                if not entry['path'].lower().endswith('.loc'):
                    continue
                files.append((pack.label, entry['path']))
                try:
                    decoded = decode_loc(pack.read(entry))
                except Exception as exc:
                    errors.append((pack.label, entry['path'], str(exc)))
                    continue
                versions[decoded['version']] = versions.get(decoded['version'], 0) + 1
                for key, text, _ in decoded['entries']:
                    entries.setdefault(key, (text, pack.label))
        self._loc = dict(entries=entries, errors=errors, files=files, versions=versions)
        return self._loc


def header_version(data):
    """Table version from a DB fragment header (0 when the version marker is absent)."""
    pos = 0
    if data.startswith(bytes([253, 254, 252, 255])):
        size = struct.unpack_from('<H', data, 4)[0]
        pos = 6 + size * 2
    if data[pos:pos + 4] == bytes([252, 253, 254, 255]):
        return struct.unpack_from('<i', data, pos + 4)[0]
    return 0


def open_game_data(environ=None):
    from inspect_db import schemas
    return GameData(discover_packs(environ), schemas(SUBSET_SCHEMA))
