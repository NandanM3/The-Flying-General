"""V0.2.1 opening-correction packaging and guarded implementation tests."""
import hashlib
import json
import pathlib
import sys
import unittest

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))

from audit_pack import index_pack
from build_mvp_v021 import OUTPUT_NAME, SCRIPT_PATH, build_script_v021


class V021OpeningTests(unittest.TestCase):
    def test_v021_source_compiles_and_contains_guarded_opening_operations(self):
        script = build_script_v021().decode('utf-8')
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.compile(script)
        for required in (
            'reassert_zero_regions', 'ensure_leader_and_deployable',
            'ensure_starting_army', 'ensure_companions', 'ensure_treasury',
            'ensure_regionless', 'set_is_deployable(true)',
            'replenish_action_points', 'assign_faction_leader',
            'settlement_gifted_as_if_by_payload',
        ):
            self.assertIn(required, script)

    def test_v021_preserves_v02_faction_and_character_identifiers(self):
        script = build_script_v021().decode('utf-8')
        for key in (
            '3k_main_faction_gao_gan', '3k_main_faction_dong_zhuo',
            '3k_main_faction_yuan_shao',
            '3k_main_template_historical_lu_bu_hero_fire',
            '3k_main_template_historical_lady_diao_chan_hero_water',
            '3k_main_template_historical_gao_shun_hero_fire',
        ):
            self.assertIn(key, script)

    @unittest.skipUnless((ROOT / 'dist/fgll_190_mvp_v02.pack').exists() and (ROOT / 'dist/fgll_190_mvp_v021.pack').exists(), 'Requires local historical artifacts or proprietary audit data')
    def test_v021_is_separate_and_does_not_overwrite_v02_baseline(self):
        baseline = ROOT / 'dist/fgll_190_mvp_v02.pack'
        opening = ROOT / 'dist/fgll_190_mvp_v021.pack'
        self.assertTrue(baseline.exists())
        self.assertTrue(opening.exists())
        self.assertEqual(hashlib.sha256(baseline.read_bytes()).hexdigest(),
                         '5f41d3cc8596fd9cbb69333b36ed57b6176393276597e7b3cb48dac341be73b9')

    def test_v021_report_matches_pack_when_built(self):
        artifact = ROOT / 'dist' / OUTPUT_NAME
        report_path = ROOT / 'dist/mvp-v021-build.json'
        if not artifact.exists() or not report_path.exists():
            self.skipTest('V0.2.1 artifact has not been built')
        report = json.loads(report_path.read_text(encoding='utf-8'))
        self.assertEqual(report['artifact'], OUTPUT_NAME)
        self.assertEqual(report['baseline'], 'V0.2')
        self.assertEqual(report['baseline_sha256'],
                         '5f41d3cc8596fd9cbb69333b36ed57b6176393276597e7b3cb48dac341be73b9')
        self.assertEqual(report['sha256'], hashlib.sha256(artifact.read_bytes()).hexdigest())
        self.assertFalse(report['runtime_tested'])
        self.assertFalse(report['deployed'])
        self.assertFalse(report['dlc_ownership_bypassed'])
        self.assertEqual(sorted(e['path'] for e in index_pack(artifact)['entries']), [SCRIPT_PATH])


if __name__ == '__main__':
    unittest.main(verbosity=2)
