"""V0.2.5 opening diagnostic candidate: polled force confirmation and probes.

These run against the mocked engine only. The asynchronous-force scenario is a
hypothesis model of the engine, not evidence of how the engine behaves.
"""
import pathlib
import re
import sys
import unittest

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from build_mvp_v025 import SCRIPT_PATH, build_script_v025

HOST = '3k_main_faction_gao_gan'
DONG = '3k_main_faction_dong_zhuo'
YUAN = '3k_main_faction_yuan_shao'
LU_BU = '3k_main_template_historical_lu_bu_hero_fire'
DIAO = '3k_main_template_historical_lady_diao_chan_hero_water'
GAO = '3k_main_template_historical_gao_shun_hero_fire'
BUNDLE = '3k_dlc04_effect_bundle_free_force'
TAG = '[FGLL 190 V025 HOST]'


def lua_list(table):
    return [table[i] for i in range(1, len(table) + 1)]


class V025Base(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.mock = self.lua.execute(
            (ROOT / 'tests/mock_mvp_v024_campaign.lua').read_text())
        self.mock['options']['use_clock'] = True
        self.config = self.lua.execute(
            (ROOT / 'src/campaigns/flying_general/config_v025.lua').read_text())
        self.script = build_script_v025().decode('utf-8')
        self.runner = self.lua.eval(
            'function(source, env) local f = assert(loadstring(source)); '
            'setfenv(f, env); f() end')

    def arm(self):
        self.runner(self.script, self.mock['env'])
        self.mock['run_first_tick_callbacks']()
        self.mock['fire_turn_start'](HOST, 1)

    def run_everything(self):
        self.arm()
        self.mock['run_all_callbacks']()
        return '\n'.join(str(x) for x in lua_list(self.mock['logs']))

    def assert_nothing_transferred(self):
        self.assertEqual(len(lua_list(self.mock['region_transfer_calls'])), 0)
        self.assertEqual(self.mock['region_owner']('3k_main_region_taiyuan'), HOST)
        self.assertEqual(self.mock['region_owner']('3k_main_region_shangdang'), HOST)
        self.assertFalse(self.mock['has_saved']('fgll_v025_host', 'prepared'))
        self.assertFalse(self.mock['has_saved']('fgll_v025_opening', 'complete'))


class V025BuildTests(V025Base):
    def test_script_compiles_with_versioned_identifiers(self):
        LuaRuntime(unpack_returned_tuples=True).compile(self.script)
        self.assertEqual(SCRIPT_PATH, 'script/campaign/mod/zzzz_fgll_190_v025.lua')
        self.assertIn('fgll_v025_opening_turn_start', self.script)
        self.assertIn('[FGLL 190 V025]', self.script)
        self.assertNotIn('[FGLL 190 MVP]', self.script)
        self.assertNotIn('owning_military_force', self.script)
        self.assertNotIn('commanded_military_force_retinue', self.script)

    def test_deferred_systems_are_not_packaged(self):
        for absent in ('fgll_mercenary_adapter', 'fgll_momentum_adapter',
                       'enable_diplomacy', 'CampaignBattleLoggedEvent'):
            self.assertNotIn(absent, self.script)

    def test_single_opening_table_and_versioned_state(self):
        source = (ROOT / 'src/campaigns/flying_general/config_v025.lua').read_text(
            encoding='utf-8')
        self.assertEqual(len(re.findall(r'\bopening\s*=', source)), 1)
        mvp = self.config['mvp']
        self.assertEqual(mvp['state']['group'], 'fgll_190_v025')
        self.assertEqual(mvp['host_transition']['state_group'], 'fgll_v025_host')
        self.assertEqual(mvp['opening']['state_group'], 'fgll_v025_opening')
        timing = mvp['timing']
        window = (timing['host_transition_delay']
                  + timing['force_poll_delay'] * timing['force_poll_attempts'])
        # Shared bootstrap must not run while the host opening may still poll.
        self.assertGreater(timing['bootstrap_delay'], window)


class V025OpeningTests(V025Base):
    def test_synchronous_force_completes_opening(self):
        logs = self.run_everything()
        self.assertNotIn('BLOCKER', logs)
        self.assertIn('STEP create_or_reuse_lu_bu_force ok=true status=ready', logs)
        self.assertIn('END host_prepare complete=true regions=0', logs)
        self.assertIn('opening_ready=true', logs)
        self.assertTrue(self.mock['has_saved']('fgll_v025_opening', 'complete'))

    def test_async_force_is_awaited_before_companions_and_transfer(self):
        self.mock['options']['force_creation_async_delay'] = 1.2
        logs = self.run_everything()
        self.assertNotIn('BLOCKER', logs)
        self.assertIn('status=pending', logs)
        self.assertIn('POLL lu_bu_force attempt=1/8 ok=false', logs)
        self.assertRegex(logs, r'STEP confirm_lu_bu_force ok=true .* after_polls=[2-4]')
        self.assertIn('END host_prepare complete=true regions=0', logs)
        events = [str(e) for e in lua_list(self.mock['events'])]
        spawned = events.index('force_spawned:3k_main_region_taiyuan')
        attach = next(i for i, e in enumerate(events) if e.startswith('attach:'))
        first_transfer = next(i for i, e in enumerate(events) if e.startswith('transfer:'))
        self.assertLess(spawned, attach)
        self.assertLess(spawned, first_transfer)
        # Exactly one creation request despite several polls.
        self.assertEqual(len(lua_list(self.mock['force_calls'])), 1)
        lu_bu = self.mock['get_character'](LU_BU)
        self.assertEqual(self.mock['get_character'](DIAO)['retinue_force'], lu_bu['force'])
        self.assertEqual(self.mock['get_character'](GAO)['retinue_force'], lu_bu['force'])
        self.assertIsNone(self.mock['vassal_of'][HOST])
        self.assertTrue(self.mock['war_pairs'][HOST + '|' + DONG])
        self.assertIsNotNone(self.mock['factions'][HOST]['bundles'][BUNDLE])
        # Shared bootstrap ran after the opening finished and saw it complete.
        self.assertLess(logs.index('END host_prepare'), logs.index('END bootstrap'))
        self.assertIn('opening_ready=true', logs)

    def test_force_never_appears_blocks_after_bounded_wait_without_transfer(self):
        self.mock['options']['force_creation_async_delay'] = 999
        logs = self.run_everything()
        self.assertIn('POLL lu_bu_force attempt=8/8 ok=false', logs)
        self.assertNotIn('attempt=9/', logs)
        self.assertIn('BLOCKER host_prepare army_failed:lu_bu_force_not_created_after_wait', logs)
        self.assertIn('PROBE stage=blocked_at_force_poll', logs)
        self.assertEqual(len(lua_list(self.mock['force_calls'])), 1)
        self.assertEqual(len(lua_list(self.mock['attach_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['deal_calls'])), 0)
        self.assert_nothing_transferred()
        self.assertEqual(self.mock['vassal_of'][HOST], YUAN)

    def test_create_force_error_is_labelled_with_the_failing_call(self):
        cm = self.mock['env']['cm']
        self.lua.eval('function(cm) cm.create_force_with_existing_general = '
                      'function() error("engine rejected") end end')(cm)
        logs = self.run_everything()
        self.assertIn('BLOCKER host_prepare army_failed:create_force_with_existing_general:', logs)
        self.assertIn('engine rejected', logs)
        self.assert_nothing_transferred()

    def test_probe_capability_and_treasury_lines_are_emitted(self):
        logs = self.run_everything()
        self.assertIn(TAG + ' CAPABILITY cm.create_force_with_existing_general=function', logs)
        self.assertIn('global.spawn_character_create_army=nil', logs)
        self.assertIn(TAG + ' PROBE stage=before_opening treasury=2000 regions=2', logs)
        self.assertIn('PROBE stage=after_leader', logs)
        self.assertIn('lu_bu_is_leader=true', logs)
        self.assertIn('PROBE stage=complete', logs)
        self.assertIn(TAG + ' TREASURY turn=1 treasury=2000 regions=2', logs)
        self.assertIn('STEP funds ok=true result=treasury_ready:before=2000;after=7000', logs)
        self.assertIn('START_STATE vassal_master=' + YUAN, logs)

    def test_treasury_trace_is_read_only_and_bounded(self):
        self.run_everything()
        before = len(lua_list(self.mock['logs']))
        self.mock['fire_turn_start'](HOST, 2)
        self.mock['fire_turn_start'](HOST, 5)
        logs = [str(x) for x in lua_list(self.mock['logs'])][before:]
        self.assertEqual([l for l in logs if 'TREASURY' in l],
                         [TAG + ' TREASURY turn=2 treasury=7000 regions=0 forces=2 '
                          'regionless_bundle=true'])

    def test_duplicate_companion_still_blocks_without_mutation(self):
        self.mock['add_character'](self.lua.table_from({'template': DIAO, 'faction': HOST}))
        self.mock['add_character'](self.lua.table_from({'template': DIAO, 'faction': DONG}))
        logs = self.run_everything()
        self.assertIn('BLOCKER host_prepare', logs)
        self.assertIn('duplicate_character', logs)
        for key in ('force_calls', 'move_calls', 'create_calls'):
            self.assertEqual(len(lua_list(self.mock[key])), 0)
        self.assert_nothing_transferred()


if __name__ == '__main__':
    unittest.main(verbosity=2)
