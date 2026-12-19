"""Static packaging checks for the separate V0.1.1 frontend-priority build."""
import hashlib
import json
import pathlib
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))

from audit_pack import index_pack
from build_mvp import DB_ROW, SCRIPT_PATH, TABLE, build_script
from build_mvp_v011 import DB_PATH, OUTPUT_NAME, V011_GUID, build_artifact_v011
from build_probe import pack_bytes
from inspect_db import decode, schemas


class V011BuildTests(unittest.TestCase):
    @unittest.skipUnless((ROOT / 'audit/190-expanded/pack-index.json').exists(), 'Requires local historical artifacts or proprietary audit data')
    def test_fragment_has_priority_and_keeps_same_frontend_row(self):
        self.assertTrue(DB_PATH.startswith('db/frontend_factions_tables/@'))
        self.assertLess(DB_PATH.rsplit('/', 1)[1], 'data__')
        files = build_artifact_v011()
        self.assertEqual(set(files), {DB_PATH, SCRIPT_PATH})
        self.assertEqual(files[SCRIPT_PATH], build_script())
        decoded = decode(files[DB_PATH], schemas()[TABLE])
        self.assertEqual(decoded['guid'], V011_GUID)
        self.assertEqual(decoded['rows'], [DB_ROW])
        self.assertEqual(DB_ROW['active_years_start'], 190)
        self.assertEqual(DB_ROW['active_years_end'], 199)

    @unittest.skipUnless((ROOT / 'audit/190-expanded/pack-index.json').exists(), 'Requires local historical artifacts or proprietary audit data')
    def test_pack_is_deterministic_isolated_and_round_trips(self):
        files = build_artifact_v011()
        self.assertEqual(build_artifact_v011(), files)
        packed = pack_bytes(files)
        self.assertEqual(pack_bytes(files), packed)
        path = ROOT / 'build/mvp_v011/test_roundtrip.pack'
        path.parent.mkdir(parents=True, exist_ok=True)
        try:
            path.write_bytes(packed)
            indexed = index_pack(path)
            self.assertEqual(sorted(e['path'] for e in indexed['entries']), sorted(files))
            with path.open('rb') as stream:
                for entry in indexed['entries']:
                    stream.seek(entry['offset'])
                    self.assertEqual(stream.read(entry['size']), files[entry['path']])
        finally:
            path.unlink(missing_ok=True)

    def test_build_report_matches_separate_artifact(self):
        artifact = ROOT / 'dist' / OUTPUT_NAME
        report_path = ROOT / 'dist/mvp-v011-build.json'
        if not artifact.exists() or not report_path.exists():
            self.skipTest('V0.1.1 artifact has not been built')
        report = json.loads(report_path.read_text(encoding='utf-8'))
        self.assertEqual(report['artifact'], OUTPUT_NAME)
        self.assertEqual(report['sha256'], hashlib.sha256(artifact.read_bytes()).hexdigest())
        self.assertEqual(report['bytes'], artifact.stat().st_size)
        self.assertEqual(report['virtual_paths'], sorted([DB_PATH, SCRIPT_PATH]))
        self.assertTrue(report['reused_v01_gameplay_script'])
        self.assertFalse(report['dlc_ownership_bypassed'])
        self.assertFalse(report['runtime_tested'])
        self.assertFalse(report['deployed'])
        self.assertEqual(sorted(e['path'] for e in index_pack(artifact)['entries']),
                         sorted([DB_PATH, SCRIPT_PATH]))


if __name__ == '__main__':
    unittest.main(verbosity=2)
