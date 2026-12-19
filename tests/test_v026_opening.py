"""V0.2.6 opening: native MODIFY_CHARACTER:create_force and landless start.

Mocked engine only. The scenario switches (legacy wrapper no-op, Lu Bu
starting as a Dong Zhuo commander, six-unit retinue cap, deployability gate)
model the V0.2.5 runtime observations and the public 3K reference; passing
here is not engine verification.
"""
import pathlib
import subprocess
import sys
import tempfile
import unittest

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from build_mvp_v026 import SCRIPT_PATH, build_script_v026

HOST = '3k_main_faction_gao_gan'
DONG = '3k_main_faction_dong_zhuo'
YUAN = '3k_main_faction_yuan_shao'
LU_BU = '3k_main_template_historical_lu_bu_hero_fire'
DIAO = '3k_main_template_historical_lady_diao_chan_hero_water'
GAO = '3k_main_template_historical_gao_shun_hero_fire'
BUNDLE = '3k_dlc04_effect_bundle_free_force'
TAG = '[FGLL 190 V026 HOST]'
FORCE_ID = 'fgll_v026_lu_bu_force'


def lua_list(table):
    return [table[i] for i in range(1, len(table) + 1)]


class V026Base(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.mock = self.lua.execute(
            (ROOT / 'tests/mock_mvp_v024_campaign.lua').read_text())
        options = self.mock['options']
        options['use_clock'] = True
        # Observed in V0.2.5: the legacy wrapper silently creates nothing.
        options['legacy_wrapper_noop'] = True
        # Public 3K reference / game rules modelled as hard constraints.
        options['max_units_per_general'] = 6
        options['require_deployable'] = True
        # Observed in V0.2.5: Lu Bu starts in Dong Zhuo's faction leading a force.
        lu_bu = self.mock['get_character'](LU_BU)
        lu_bu['faction'] = DONG
        self.mock['add_force'](DONG, 70, 5, lu_bu['cqi'])
        self.config = self.lua.execute(
            (ROOT / 'src/campaigns/flying_general/config_v026.lua').read_text())
        self.script = build_script_v026().decode('utf-8')
        self.runner = self.lua.eval(
            'function(source, env) local f = assert(loadstring(source)); '
            'setfenv(f, env); f() end')

    def run_everything(self, script=None):
        self.runner(script or self.script, self.mock['env'])
        self.mock['run_first_tick_callbacks']()
        self.mock['fire_turn_start'](HOST, 1)
        self.mock['run_all_callbacks']()
        return '\n'.join(str(x) for x in lua_list(self.mock['logs']))

    def assert_settlements_kept(self):
        self.assertEqual(len(lua_list(self.mock['region_transfer_calls'])), 0)
        self.assertEqual(self.mock['region_owner']('3k_main_region_taiyuan'), HOST)
        self.assertEqual(self.mock['region_owner']('3k_main_region_shangdang'), HOST)
        self.assertFalse(self.mock['has_saved']('fgll_v026_opening', 'complete'))


class V026BuildTests(V026Base):
    def test_script_compiles_and_uses_native_character_create_force(self):
        LuaRuntime(unpack_returned_tuples=True).compile(self.script)
        self.assertEqual(SCRIPT_PATH, 'script/campaign/mod/zzzz_fgll_190_v026.lua')
        self.assertIn("call('modify_character.create_force'", self.script)
        self.assertIn('modify:create_force(region_key, opening.unit_list', self.script)
        self.assertNotIn('create_force_with_existing_general(', self.script)
        self.assertNotIn('owning_military_force', self.script)
        for absent in ('fgll_mercenary_adapter', 'fgll_momentum_adapter', 'enable_diplomacy'):
            self.assertNotIn(absent, self.script)

    def test_config_is_one_retinue_and_versioned(self):
        opening = self.config['mvp']['opening']
        units = opening['unit_list'].split(',')
        self.assertTrue(all(units))
        self.assertLessEqual(len(units), opening['max_units_per_retinue'])
        self.assertEqual(opening['max_units_per_retinue'], 6)
        self.assertGreaterEqual(len(units), opening['min_units'])
        self.assertEqual(opening['force_id'], FORCE_ID)
        self.assertEqual(opening['force_health_percentage'], 100)
        self.assertTrue(opening['require_zero_regions'])
        mvp = self.config['mvp']
        self.assertEqual(mvp['state']['group'], 'fgll_190_v026')
        self.assertEqual(mvp['host_transition']['state_group'], 'fgll_v026_host')
        timing = mvp['timing']
        window = (timing['host_transition_delay']
                  + timing['force_poll_delay'] * timing['force_poll_attempts'])
        self.assertGreater(timing['bootstrap_delay'], window)
        # The polling window is unchanged from V0.2.5 (not simply raised).
        self.assertEqual(timing['force_poll_delay'], 0.5)
        self.assertEqual(timing['force_poll_attempts'], 8)


class V026OpeningTests(V026Base):
    def test_scenario_reproduces_v025_runtime_failure(self):
        # Guard on the mock itself: the unchanged V0.2.5 script must fail here
        # the way it failed in the game (docs/diagnostics/2026-12-19-v025-*).
        from build_mvp_v025 import build_script_v025
        logs = self.run_everything(build_script_v025().decode('utf-8'))
        self.assertIn('STEP establish_lu_bu_leadership ok=true result=moved:leader_ready', logs)
        self.assertRegex(logs, r'PROBE stage=after_leader .*lu_bu_is_leader=true '
                         r'lu_bu_has_force=false')
        self.assertIn('POLL lu_bu_force attempt=8/8 ok=false result=lu_bu_has_no_force', logs)
        self.assertIn('BLOCKER host_prepare army_failed:lu_bu_force_not_created_after_wait', logs)
        self.assert_settlements_kept()

    def test_observed_scenario_completes_with_landless_start(self):
        logs = self.run_everything()
        self.assertNotIn('BLOCKER', logs)
        # The army comes from the documented character-level call, exactly once.
        calls = [dict(c) for c in lua_list(self.mock['force_calls'])]
        self.assertEqual(len(calls), 1)
        call = calls[0]
        self.assertEqual(call['method'], 'character')
        self.assertEqual(call['region_key'], '3k_main_region_taiyuan')
        self.assertEqual(call['id'], FORCE_ID)
        self.assertEqual(call['health'], 100)
        self.assertEqual(call['orientation'], 1.5)
        self.assertEqual(len(call['unit_list'].split(',')), 6)
        self.assertIn('method=modify_character.create_force', logs)
        self.assertIn('deployable=true', logs)
        self.assertIn(TAG + ' EVENT ScriptedForceCreated id=' + FORCE_ID, logs)
        self.assertIn('EVENT MilitaryForceCreated faction=' + HOST + ' general=' + LU_BU, logs)

        lu_bu = self.mock['get_character'](LU_BU)
        self.assertEqual(lu_bu['faction'], HOST)
        self.assertTrue(lu_bu['has_force'])
        self.assertEqual(self.mock['forces'][lu_bu['force']]['units'], 6)
        self.assertEqual(self.mock['factions'][HOST]['leader_cqi'], lu_bu['cqi'])
        self.assertEqual(self.mock['get_character'](DIAO)['retinue_force'], lu_bu['force'])
        self.assertEqual(self.mock['get_character'](GAO)['retinue_force'], lu_bu['force'])
        self.assertIsNone(self.mock['vassal_of'][HOST])
        self.assertTrue(self.mock['war_pairs'][HOST + '|' + DONG])

        # Landless start: every settlement handed to Yuan Shao, survival bundle on.
        self.assertEqual(self.mock['region_owner']('3k_main_region_taiyuan'), YUAN)
        self.assertEqual(self.mock['region_owner']('3k_main_region_shangdang'), YUAN)
        self.assertIsNotNone(self.mock['factions'][HOST]['bundles'][BUNDLE])
        self.assertIn('END host_prepare complete=true regions=0', logs)
        self.assertIn('opening_ready=true', logs)
        events = [str(e) for e in lua_list(self.mock['events'])]
        spawned = events.index('force_spawned:3k_main_region_taiyuan')
        transfers = [i for i, e in enumerate(events) if e.startswith('transfer:')]
        self.assertEqual(len(transfers), 2)
        self.assertLess(spawned, min(transfers))
        self.assertTrue(self.mock['has_saved']('fgll_v026_opening', 'complete'))

    def test_landless_start_persists_into_turn_two(self):
        self.run_everything()
        before = len(lua_list(self.mock['logs']))
        self.mock['fire_turn_start'](HOST, 2)
        logs = [str(x) for x in lua_list(self.mock['logs'])][before:]
        trace = [line for line in logs if 'TREASURY' in line]
        self.assertEqual(len(trace), 1)
        self.assertIn('regions=0', trace[0])
        self.assertIn('regionless_bundle=true', trace[0])

    def test_no_army_means_no_landless_transfer(self):
        self.mock['options']['allow_create_force'] = False
        logs = self.run_everything()
        self.assertIn('POLL lu_bu_force attempt=8/8 ok=false', logs)
        self.assertIn('BLOCKER host_prepare army_failed:lu_bu_force_not_created_after_wait', logs)
        self.assertEqual(len(lua_list(self.mock['attach_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['deal_calls'])), 0)
        self.assert_settlements_kept()
        self.assertEqual(self.mock['vassal_of'][HOST], YUAN)

    def test_async_creation_is_awaited_with_single_request(self):
        self.mock['options']['force_creation_async_delay'] = 1.2
        logs = self.run_everything()
        self.assertNotIn('BLOCKER', logs)
        self.assertIn('status=pending', logs)
        self.assertEqual(len(lua_list(self.mock['force_calls'])), 1)
        self.assertIn('END host_prepare complete=true regions=0', logs)

    def test_oversized_unit_list_fails_closed_before_engine_call(self):
        units = self.config['mvp']['opening']['unit_list']
        oversized = self.script.replace(
            "unit_list='" + units + "'",
            "unit_list='" + units + ",3k_main_unit_water_archers'")
        self.assertNotEqual(oversized, self.script)
        logs = self.run_everything(oversized)
        self.assertIn('BLOCKER host_prepare army_failed:unit_list_exceeds_one_retinue:7', logs)
        self.assertEqual(len(lua_list(self.mock['force_calls'])), 0)
        self.assert_settlements_kept()

    def test_engine_error_names_the_native_call(self):
        cm = self.mock['env']['cm']
        self.lua.eval('''function(cm)
            local original = cm.modify_character
            cm.modify_character = function(self, target)
                local m = original(self, target)
                if m.create_force then
                    m.create_force = function() error("bad argument #4") end
                end
                return m
            end
        end''')(cm)
        logs = self.run_everything()
        self.assertIn('BLOCKER host_prepare army_failed:modify_character.create_force:', logs)
        self.assertIn('bad argument #4', logs)
        self.assert_settlements_kept()

    def test_probe_reports_deployability_and_capabilities(self):
        logs = self.run_everything()
        self.assertIn('CAPABILITY modify_character.create_force=function '
                      'modify_character.default_force_orientation_angle=function '
                      'character.get_is_deployable=function', logs)
        self.assertRegex(logs, r'PROBE stage=before_opening .*lu_bu_faction=' + DONG
                         + r' .*lu_bu_has_force=true .*lu_bu_is_deployed=true')
        self.assertRegex(logs, r'PROBE stage=after_leader .*lu_bu_has_force=false '
                         r'.*lu_bu_deployable=true lu_bu_is_deployed=false')

    def test_duplicate_companion_still_blocks_without_mutation(self):
        self.mock['add_character'](self.lua.table_from({'template': DIAO, 'faction': HOST}))
        self.mock['add_character'](self.lua.table_from({'template': DIAO, 'faction': DONG}))
        logs = self.run_everything()
        self.assertIn('duplicate_character', logs)
        for key in ('force_calls', 'move_calls', 'create_calls'):
            self.assertEqual(len(lua_list(self.mock[key])), 0)
        self.assert_settlements_kept()


class FindCallShapesToolTests(unittest.TestCase):
    def test_reports_calls_definitions_and_units_with_relative_paths(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            scripts = root / 'audit' / 'x' / 'extracted' / 'script'
            scripts.mkdir(parents=True)
            (scripts / 'sample.lua').write_text(
                'function spawn_character_create_army(faction, region, template)\n'
                '    local q = cm:query_model():character_for_template(template)\n'
                '    local m = cm:modify_character(q)\n'
                '    m:create_force(region, "3k_main_unit_fire_lance_cavalry", 1, 2, "id", 100, 0)\n'
                '    local unrelated_body_line = 1\n'
                'end\n'
                'spawn_character_create_army("f", "r", "t")\n',
                encoding='utf-8')
            result = subprocess.run(
                [sys.executable, str(ROOT / 'tools/find_call_shapes.py'), '--root', tmp],
                capture_output=True, text=True, check=True)
        out = result.stdout
        self.assertIn('## character_create_force (1 shown', out)
        self.assertIn('audit/x/extracted/script/sample.lua:4: m:create_force(region', out)
        self.assertIn('### def spawn_character_create_army', out)
        self.assertNotIn('unrelated_body_line', out)
        self.assertIn('3k_main_unit_fire_lance_cavalry: 1', out)
        self.assertNotIn(tmp, out)


if __name__ == '__main__':
    unittest.main(verbosity=2)
