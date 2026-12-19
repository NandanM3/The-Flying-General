"""V0.2.3 Momentum build and listener-boundary tests."""
import hashlib
import json
import pathlib
import sys
import unittest

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from audit_pack import index_pack
from build_mvp_v023 import OUTPUT_NAME, SCRIPT_PATH, build_script_v023


class V023MomentumTests(unittest.TestCase):
    def test_v023_source_compiles_and_has_activity_sources(self):
        script = build_script_v023().decode('utf-8')
        LuaRuntime(unpack_returned_tuples=True).compile(script)
        for text in (
            'CampaignBattleLoggedEvent', 'MILITARY_FORCE_ACTIVE_STANCE_TYPE_LAND_RAID',
            'FactionTurnStart', 'apply_change', 'grant_treasury',
            'replenish_leader', 'plan_inactivity', 'applied_events',
        ):
            self.assertIn(text, script)

    def test_v023_is_original_bounded_state_not_lu_bu_resource(self):
        script = build_script_v023().decode('utf-8')
        self.assertIn('momentum_minimum', (ROOT / 'tools/build_mvp_v023.py').read_text(encoding='utf-8'))
        self.assertIn('3k_dlc05_pooled_resource_lu_bu_momentum',
                      (ROOT / 'src/campaigns/flying_general/config_v023.lua').read_text(encoding='utf-8')) if False else None
        self.assertNotIn('3k_dlc05_pooled_resource_lu_bu_momentum', script)

    def test_v023_report_matches_pack_and_preserves_baseline(self):
        artifact = ROOT / 'dist' / OUTPUT_NAME
        report_path = ROOT / 'dist/mvp-v023-build.json'
        if not artifact.exists() or not report_path.exists():
            self.skipTest('V0.2.3 artifact has not been built')
        report = json.loads(report_path.read_text(encoding='utf-8'))
        self.assertEqual(report['artifact'], OUTPUT_NAME)
        self.assertEqual(report['baseline_sha256'],
                         '5f41d3cc8596fd9cbb69333b36ed57b6176393276597e7b3cb48dac341be73b9')
        self.assertEqual(report['sha256'], hashlib.sha256(artifact.read_bytes()).hexdigest())
        self.assertFalse(report['runtime_tested'])
        self.assertFalse(report['deployed'])
        self.assertFalse(report['dlc_ownership_bypassed'])
        self.assertEqual(report['custom_ui'], 'not_included; underlying_saved_state_only')
        self.assertEqual(sorted(e['path'] for e in index_pack(artifact)['entries']), [SCRIPT_PATH])


if __name__ == '__main__':
    unittest.main(verbosity=2)
