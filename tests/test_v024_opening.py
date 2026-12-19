"""V0.2.4 opening-fix regression, config and packaging tests."""
import hashlib
import json
import pathlib
import re
import sys
import unittest

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from audit_pack import index_pack
from build_mvp_v024 import OUTPUT_NAME, SCRIPT_PATH, build_script_v024

HOST = '3k_main_faction_gao_gan'
DONG = '3k_main_faction_dong_zhuo'
YUAN = '3k_main_faction_yuan_shao'
LU_BU = '3k_main_template_historical_lu_bu_hero_fire'
DIAO = '3k_main_template_historical_lady_diao_chan_hero_water'
GAO = '3k_main_template_historical_gao_shun_hero_fire'
MINISTER = '3k_main_template_historical_gao_minister_test'
BUNDLE = '3k_dlc04_effect_bundle_free_force'


def lua_list(table):
    return [table[i] for i in range(1, len(table) + 1)]


class V024Base(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.mock = self.lua.execute(
            (ROOT / 'tests/mock_mvp_v024_campaign.lua').read_text())
        self.config = self.lua.execute(
            (ROOT / 'src/campaigns/flying_general/config_v024.lua').read_text())
        self.script = build_script_v024().decode('utf-8')
        self.runner = self.lua.eval(
            'function(source, env) local f = assert(loadstring(source)); '
            'setfenv(f, env); f() end')

    def load_script(self):
        self.runner(self.script, self.mock['env'])

    def arm(self):
        self.load_script()
        self.mock['run_first_tick_callbacks']()
        self.mock['fire_turn_start'](HOST, 1)

    def logs(self):
        return [str(x) for x in lua_list(self.mock['logs'])]

    def run_host_opening(self):
        self.arm()
        delay = self.mock['run_next_callback']()
        self.assertEqual(delay, 0.2)


class V024ConfigAndBuildTests(V024Base):
    def test_v024_script_compiles_and_includes_prior_modules(self):
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.compile(self.script)
        for name in (
            'fgll_config', 'fgll_state', 'fgll_character_guard',
            'fgll_diplomacy_reconcile', 'fgll_landless_survival',
            'fgll_start_guard', 'fgll_opening_sequence', 'fgll_momentum',
            'fgll_mercenary_contracts', 'fgll_patronage', 'fgll_mvp_adapter',
            'fgll_opening_adapter', 'fgll_mercenary_adapter',
            'fgll_momentum_adapter',
        ):
            self.assertIn('local ' + name + ' =', self.script)
        for required in (
            'create_force_with_existing_general', 'add_existing_character_as_retinue',
            'settlement_gifted_as_if_by_payload', 'is_embedded_in_military_force',
            'military_force_retinues', 'ensure_lu_bu_force',
        ):
            self.assertIn(required, self.script)

    def test_defect_two_null_interface_call_is_absent(self):
        self.assertNotIn('owning_military_force', self.script)
        self.assertNotIn('commanded_military_force_retinue', self.script)
        # The mock exposes a truthy null retinue whose owning_military_force
        # raises if called; completing the opening proves it is not called.
        self.run_host_opening()
        self.assertNotIn('owning_military_force called',
                         '\n'.join(self.logs()))

    def test_defect_three_single_clean_opening_table(self):
        source = (ROOT / 'src/campaigns/flying_general/config_v024.lua').read_text(
            encoding='utf-8')
        self.assertEqual(len(re.findall(r'\bopening\s*=', source)), 1)
        opening = self.config['mvp']['opening']
        self.assertEqual(opening['state_group'], 'fgll_v024_opening')
        self.assertEqual(opening['state_key'], 'complete')
        self.assertEqual(opening['min_units'], 12)
        self.assertEqual(int(opening['min_units']), 12)
        self.assertTrue(opening['require_zero_regions'])
        self.assertEqual(opening['min_forces'], 1)
        self.assertTrue(opening['require_at_war_with_enemy'])
        units = opening['unit_list'].split(',')
        self.assertGreaterEqual(len(units), opening['min_units'])
        self.assertTrue(all(units))
        self.assertEqual(self.config['mvp']['host_transition']['state_group'],
                         'fgll_v024_host')
        self.assertEqual(self.config['mvp']['state']['group'], 'fgll_190_v024')
        deferred = self.config['mvp']['deferred']
        self.assertTrue(deferred['gao_gan_mechanic_suppression'])
        self.assertTrue(deferred['advanced_court_cleanup'])
        self.assertTrue(deferred['momentum_custom_ui'])


class V024OpeningFlowTests(V024Base):
    def test_full_opening_creates_force_attaches_and_transfers_after_force(self):
        self.run_host_opening()
        logs = '\n'.join(self.logs())
        self.assertNotIn('BLOCKER', logs)
        for marker in (
            'STEP establish_lu_bu_leadership ok=true',
            'STEP create_or_reuse_lu_bu_force ok=true result=created_force:14',
            'STEP attach_companion role=companion ok=true',
            'STEP attach_companion role=lieutenant ok=true',
            'STEP break_vassalage ok=true',
            'STEP declare_war ok=true',
            'STEP apply_landless_support ok=true',
            'STEP verify_active_force ok=true',
            'STEP transfer_regions ok=true result=regions_transferred:2',
            'END host_prepare complete=true regions=0',
        ):
            self.assertIn(marker, logs)
        events = lua_list(self.mock['events'])
        force_index = events.index('create_force:3k_main_region_taiyuan')
        transfer_indices = [i for i, e in enumerate(events) if e.startswith('transfer:')]
        self.assertEqual(len(transfer_indices), 2)
        self.assertLess(force_index, min(transfer_indices))
        for prefix in ('break_vassalage:', 'declare_war:', 'apply_bundle:'):
            index = next(i for i, e in enumerate(events) if e.startswith(prefix))
            self.assertLess(index, min(transfer_indices))

        lu_bu = self.mock['get_character'](LU_BU)
        gao = self.mock['get_character'](GAO)
        diao = self.mock['get_character'](DIAO)
        self.assertEqual(lu_bu['faction'], HOST)
        self.assertTrue(lu_bu['has_force'])
        force_cqi = lu_bu['force']
        self.assertEqual(self.mock['forces'][force_cqi]['units'], 14)
        # Defect 1 regression: a retinue does not lead a force, but is verified
        # via the owning force identity and retinue/embedded state.
        self.assertFalse(gao['has_force'])
        self.assertEqual(gao['retinue_force'], force_cqi)
        self.assertFalse(diao['has_force'])
        self.assertEqual(diao['retinue_force'], force_cqi)
        self.assertIn('STEP attach_companion role=lieutenant ok=true result=attached', logs)
        self.assertEqual(self.mock['factions'][HOST]['leader_cqi'], lu_bu['cqi'])
        self.assertIsNone(self.mock['vassal_of'][HOST])
        self.assertTrue(self.mock['war_pairs'][HOST + '|' + DONG])
        self.assertEqual(self.mock['regions']['3k_main_region_taiyuan']['owner'], YUAN)
        self.assertEqual(self.mock['regions']['3k_main_region_shangdang']['owner'], YUAN)
        self.assertIsNotNone(self.mock['factions'][HOST]['bundles'][BUNDLE])
        self.assertGreaterEqual(self.mock['factions'][HOST]['treasury'], 5000)
        self.assertTrue(self.mock['has_saved']('fgll_v024_host', 'prepared'))
        self.assertTrue(self.mock['has_saved']('fgll_v024_opening', 'complete'))
        # Advanced inherited court cleanup is intentionally deferred.
        self.assertEqual(self.mock['template_faction'](MINISTER), HOST)
        self.assertEqual(self.mock['count_template'](MINISTER), 1)

    def test_full_callback_run_passes_shared_bootstrap_without_blockers(self):
        self.arm()
        self.mock['run_all_callbacks']()
        logs = '\n'.join(self.logs())
        self.assertNotIn('BLOCKER', logs)
        self.assertIn('END bootstrap', logs)
        self.assertIn('opening_ready=true', logs)
        state = self.mock['get_saved']('fgll_190_v024', 'state')
        self.assertIsNotNone(state)
        self.assertIn('diaochan=ok', state)
        self.assertIn('vassalage=ok', state)
        self.assertIn('war=ok', state)
        self.assertEqual(len(lua_list(self.mock['region_transfer_calls'])), 2)

    def test_attachment_verification_failure_blocks_before_any_transfer(self):
        self.mock['options']['allow_attach'] = False
        self.run_host_opening()
        logs = '\n'.join(self.logs())
        self.assertIn('retinue_attachment_not_confirmed', logs)
        self.assertIn('BLOCKER host_prepare', logs)
        self.assertEqual(len(lua_list(self.mock['region_transfer_calls'])), 0)
        self.assertEqual(self.mock['region_owner']('3k_main_region_taiyuan'), HOST)
        self.assertEqual(self.mock['region_owner']('3k_main_region_shangdang'), HOST)
        self.assertFalse(self.mock['has_saved']('fgll_v024_host', 'prepared'))
        self.assertFalse(self.mock['has_saved']('fgll_v024_opening', 'complete'))
        self.assertEqual(self.mock['vassal_of'][HOST], YUAN)

    def test_force_creation_failure_blocks_before_any_transfer(self):
        self.mock['options']['allow_create_force'] = False
        self.run_host_opening()
        logs = '\n'.join(self.logs())
        self.assertIn('army_failed:', logs)
        self.assertIn('lu_bu_force_not_created', logs)
        self.assertEqual(len(lua_list(self.mock['region_transfer_calls'])), 0)
        self.assertEqual(self.mock['region_owner']('3k_main_region_taiyuan'), HOST)
        self.assertEqual(self.mock['region_owner']('3k_main_region_shangdang'), HOST)
        self.assertFalse(self.mock['get_character'](LU_BU)['has_force'])
        self.assertFalse(self.mock['has_saved']('fgll_v024_host', 'prepared'))

    def test_preflight_duplicate_companion_blocks_without_mutation(self):
        first = self.mock['add_character'](self.lua.table_from(
            {'template': DIAO, 'faction': HOST}))
        second = self.mock['add_character'](self.lua.table_from(
            {'template': DIAO, 'faction': DONG}))
        self.assertNotEqual(first, second)
        self.assertEqual(self.mock['count_template'](DIAO), 2)
        self.run_host_opening()
        logs = '\n'.join(self.logs())
        self.assertIn('BLOCKER host_prepare', logs)
        self.assertIn('duplicate_character', logs)
        self.assertEqual(len(lua_list(self.mock['force_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['move_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['create_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['region_transfer_calls'])), 0)
        self.assertEqual(self.mock['region_owner']('3k_main_region_taiyuan'), HOST)

    def snapshot(self):
        factory = self.lua.execute(
            (ROOT / 'src/adapters/three_kingdoms_mvp.lua').read_text())
        return factory(self.mock['env'])['snapshot'](self.config)

    def test_repeated_same_cqi_is_one_character(self):
        cqi = self.mock['add_character'](self.lua.table_from(
            {'template': DIAO, 'faction': HOST}))
        self.mock['add_character'](self.lua.table_from(
            {'cqi': cqi, 'template': DIAO, 'faction': HOST}))
        snapshot = self.snapshot()
        self.assertIsNone(snapshot['error'])
        living = lua_list(snapshot['characters'][DIAO]['living'])
        self.assertEqual(len(living), 1)
        self.assertEqual(living[0]['cqi'], cqi)

    def assert_preflight_stops_without_mutation(self, reason):
        self.run_host_opening()
        logs = '\n'.join(self.logs())
        self.assertIn('BLOCKER host_prepare', logs)
        self.assertIn(reason, logs)
        self.assertEqual(lua_list(self.mock['events']), [])
        for key in ('force_calls', 'move_calls', 'create_calls', 'region_transfer_calls'):
            self.assertEqual(len(lua_list(self.mock[key])), 0)

    def test_same_cqi_conflicting_ownership_blocks_without_mutation(self):
        cqi = self.mock['add_character'](self.lua.table_from(
            {'template': DIAO, 'faction': HOST}))
        self.mock['add_character'](self.lua.table_from(
            {'cqi': cqi, 'template': DIAO, 'faction': DONG}))
        self.assert_preflight_stops_without_mutation('character_identity_conflict')

    def test_court_and_character_ownership_disagree_blocks_without_mutation(self):
        self.mock['add_character'](self.lua.table_from(
            {'template': DIAO, 'faction': DONG}))
        cm = self.mock['env']['cm']
        host = cm['query_faction'](cm, HOST)
        dong = cm['query_faction'](cm, DONG)
        host['character_list'] = self.lua.eval(
            'function(other) return function() return other:character_list() end end')(dong)
        self.assert_preflight_stops_without_mutation('character_ownership_mismatch')

    def test_mock_rejects_python_dict_instead_of_silently_dropping_fields(self):
        with self.assertRaisesRegex(Exception, 'requires a Lua table'):
            self.mock['add_character']({'template': DIAO, 'faction': HOST})


class V024PackagingTests(unittest.TestCase):
    def test_report_matches_pack_and_preserves_v023(self):
        artifact = ROOT / 'dist' / OUTPUT_NAME
        report_path = ROOT / 'dist/mvp-v024-build.json'
        if not artifact.exists() or not report_path.exists():
            self.skipTest('V0.2.4 artifact has not been built')
        report = json.loads(report_path.read_text(encoding='utf-8'))
        self.assertEqual(report['artifact'], OUTPUT_NAME)
        self.assertEqual(report['sha256'],
                         hashlib.sha256(artifact.read_bytes()).hexdigest())
        self.assertEqual(report['bytes'], artifact.stat().st_size)
        self.assertEqual(report['virtual_paths'], [SCRIPT_PATH])
        self.assertEqual(sorted(e['path'] for e in index_pack(artifact)['entries']),
                         [SCRIPT_PATH])
        self.assertFalse(report['runtime_tested'])
        self.assertFalse(report['deployed'])
        self.assertFalse(report['dlc_ownership_bypassed'])
        self.assertIn('gao_gan_mechanic_suppression', report['deferred'])
        self.assertIn('advanced_court_cleanup', report['deferred'])
        self.assertIn('momentum_custom_ui', report['deferred'])
        v023 = ROOT / 'dist/fgll_190_mvp_v023.pack'
        if v023.exists():
            self.assertEqual(hashlib.sha256(v023.read_bytes()).hexdigest(),
                             report['preserved_v023_sha256'])

    def test_launcher_release_copy_matches_built_pack(self):
        artifact = ROOT / 'dist' / OUTPUT_NAME
        release_pack = ROOT / 'release/Flying-General-V0.2.4-Opening/fgll_190_mvp.pack'
        if not artifact.exists() or not release_pack.exists():
            self.skipTest('V0.2.4 release copy has not been created')
        self.assertEqual(release_pack.read_bytes(), artifact.read_bytes())
        self.assertTrue((release_pack.parent / 'README.txt').exists())


if __name__ == '__main__':
    unittest.main(verbosity=2)
