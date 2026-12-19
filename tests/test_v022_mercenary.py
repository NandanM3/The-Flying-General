"""V0.2.2 mercenary/patronage build tests."""
import hashlib
import json
import pathlib
import sys
import unittest

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from audit_pack import index_pack
from build_mvp_v022 import OUTPUT_NAME, SCRIPT_PATH, build_script_v022


class V022MercenaryTests(unittest.TestCase):
    def test_v022_source_compiles_and_reuses_native_contract_modules(self):
        script = build_script_v022().decode('utf-8')
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.compile(script)
        for text in (
            'treaty_components_mercenary_contract',
            'treaty_components_military_access',
            'enable_native_contract_diplomacy',
            'plan_accept', 'plan_settlement',
            'plan_reconcile',
        ):
            self.assertIn(text, script)

    def test_v022_is_separate_and_does_not_claim_recruitment_replenishment(self):
        script = build_script_v022().decode('utf-8')
        self.assertIn('recruitment_replenishment_adapter',
                      (ROOT / 'tools/build_mvp_v022.py').read_text(encoding='utf-8'))
        self.assertNotIn('fgll_recruitment_adapter', script)
        self.assertNotIn('fgll_recovery_adapter', script)

    def test_v022_report_isolated_and_unverified(self):
        artifact = ROOT / 'dist' / OUTPUT_NAME
        report_path = ROOT / 'dist/mvp-v022-build.json'
        if not artifact.exists() or not report_path.exists():
            self.skipTest('V0.2.2 artifact has not been built')
        report = json.loads(report_path.read_text(encoding='utf-8'))
        self.assertEqual(report['artifact'], OUTPUT_NAME)
        self.assertEqual(report['baseline_sha256'],
                         '5f41d3cc8596fd9cbb69333b36ed57b6176393276597e7b3cb48dac341be73b9')
        self.assertEqual(report['sha256'], hashlib.sha256(artifact.read_bytes()).hexdigest())
        self.assertFalse(report['runtime_tested'])
        self.assertFalse(report['deployed'])
        self.assertFalse(report['dlc_ownership_bypassed'])
        self.assertEqual(sorted(e['path'] for e in index_pack(artifact)['entries']), [SCRIPT_PATH])


if __name__ == '__main__':
    unittest.main(verbosity=2)
