"""Static and mocked-boundary build checks for the V0.2 Gao Gan host pack."""
import hashlib
import json
import pathlib
import sys
import unittest

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))

from audit_pack import index_pack
from build_mvp_v02 import OUTPUT_NAME, SCRIPT_PATH, build_artifact_v02, build_script_v02
from build_probe import pack_bytes


class V02BuildTests(unittest.TestCase):
    @unittest.skipUnless((ROOT / 'audit/190-expanded/pack-index.json').exists(), 'Requires local proprietary audit indexes')
    def test_build_is_deterministic_script_only_and_collision_free(self):
        files = build_artifact_v02()
        self.assertEqual(set(files), {SCRIPT_PATH})
        self.assertEqual(build_artifact_v02(), files)
        self.assertEqual(pack_bytes(files), pack_bytes(build_artifact_v02()))
        self.assertTrue(all(path.startswith('script/') for path in files))

    def test_v02_campaign_script_compiles_and_contains_verified_host_operations(self):
        script = build_script_v02().decode('utf-8')
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.compile(script)
        self.assertIn('assign_faction_leader()', script)
        self.assertIn('settlement_gifted_as_if_by_payload', script)
        self.assertIn('add_existing_character_as_retinue', script)
        self.assertIn('3k_main_faction_gao_gan', script)
        self.assertIn('3k_main_faction_dong_zhuo', script)
        self.assertIn('3k_main_faction_yuan_shao', script)
        for experimental in ('mercenary_contracts', 'patronage', 'recruitment',
                             'recovery', 'momentum', 'narrative_events'):
            self.assertNotIn(experimental, script)

    def test_build_report_matches_v02_artifact(self):
        artifact = ROOT / 'dist' / OUTPUT_NAME
        report_path = ROOT / 'dist/mvp-v02-build.json'
        if not artifact.exists() or not report_path.exists():
            self.skipTest('V0.2 artifact has not been built')
        report = json.loads(report_path.read_text(encoding='utf-8'))
        self.assertEqual(report['artifact'], OUTPUT_NAME)
        self.assertEqual(report['sha256'], hashlib.sha256(artifact.read_bytes()).hexdigest())
        self.assertEqual(report['bytes'], artifact.stat().st_size)
        self.assertEqual(report['virtual_paths'], [SCRIPT_PATH])
        self.assertEqual(report['database_or_startpos_files'], [])
        self.assertTrue(report['reuses_v01_modules'])
        self.assertFalse(report['dlc_ownership_bypassed'])
        self.assertFalse(report['runtime_tested'])
        self.assertFalse(report['deployed'])
        self.assertEqual(sorted(e['path'] for e in index_pack(artifact)['entries']), [SCRIPT_PATH])


if __name__ == '__main__':
    unittest.main(verbosity=2)
