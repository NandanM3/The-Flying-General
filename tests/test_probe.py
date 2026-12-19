import copy
import pathlib
import sys
import unittest

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from build_probe import build_script, pack_bytes


class OpeningTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.module = self.lua.execute((ROOT / 'src/systems/landless_start.lua').read_text())
        self.config = dict(campaign='test_map', faction='test_faction', enemy='test_enemy', characters=[
            dict(role='leader', template='leader'), dict(role='companion', template='companion'),
            dict(role='lieutenant', template='lieutenant')])
        self.snapshot = dict(campaign='test_map', local_faction='test_faction', multiplayer=False,
            target=dict(exists=True, dead=False, regions=0, forces=1, leader=1),
            enemy=dict(exists=True, dead=False), at_war=True,
            characters={name: [dict(cqi=i, faction='test_faction', force=8)]
                        for i, name in enumerate(['leader', 'companion', 'lieutenant'], 1)})

    def evaluate(self):
        return self.module.evaluate(self.lua.table_from(self.config, recursive=True),
                                    self.lua.table_from(self.snapshot, recursive=True))

    def test_reusable_with_unrelated_faction_keys(self):
        self.assertTrue(self.evaluate()['ready'])

    def test_duplicate_character_in_other_court_blocks(self):
        self.snapshot['characters']['companion'].append(dict(cqi=7, faction='enemy', force=2))
        self.assertFalse(self.evaluate()['ready'])

    def test_wrong_army_blocks(self):
        self.snapshot['characters']['lieutenant'][0]['force'] = 9
        self.assertFalse(self.evaluate()['ready'])

    def test_incomplete_engine_query_fails_closed(self):
        self.snapshot['error'] = 'unsupported query'
        self.assertFalse(self.evaluate()['ready'])

    def test_existing_campaign_different_faction_not_accepted(self):
        self.snapshot['local_faction'] = 'another_player'
        self.assertFalse(self.evaluate()['ready'])

    def test_dead_or_territorial_start_blocks(self):
        for target in [dict(exists=False), dict(exists=True, dead=True, regions=0, forces=1),
                       dict(exists=True, dead=False, regions=1, forces=1)]:
            self.snapshot['target'] = target
            self.assertFalse(self.evaluate()['ready'])

    def test_unknown_war_does_not_pass(self):
        del self.snapshot['at_war']
        self.assertFalse(self.evaluate()['ready'])


class BuildTests(unittest.TestCase):
    def test_all_sources_and_bundle_compile_lua51(self):
        lua = LuaRuntime(unpack_returned_tuples=True)
        compile_lua = lua.eval('function(s, name) local f,e=loadstring(s,name); return f ~= nil,e end')
        for path in (ROOT / 'src').rglob('*.lua'):
            ok, error = compile_lua(path.read_text(encoding='utf-8'), str(path))
            self.assertTrue(ok, error)
        ok, error = compile_lua(build_script().decode(), 'bundle')
        self.assertTrue(ok, error)

    def test_probe_has_no_direct_engine_mutation_calls(self):
        script = build_script().decode()
        for forbidden in [':modify_', ':set_saved_value(', ':save_named_value(', 'io.open(',
                          ':remove_listener(', ':trigger_incident(', ':create_force']:
            self.assertNotIn(forbidden, script)

    def test_pack_rejects_duplicate_and_traversal_paths(self):
        with self.assertRaises(ValueError):
            pack_bytes({'A.lua': b'1', 'a.lua': b'2'})
        with self.assertRaises(ValueError):
            pack_bytes({'../escape.lua': b'1'})

    def test_build_is_deterministic(self):
        self.assertEqual(pack_bytes({'a.lua': build_script()}), pack_bytes({'a.lua': build_script()}))


class EngineBoundaryTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.mock = self.lua.execute((ROOT / 'tests/mock_campaign.lua').read_text())
        self.config = self.lua.execute((ROOT / 'src/campaigns/flying_general/config.lua').read_text())
        factory = self.lua.execute((ROOT / 'src/adapters/three_kingdoms_probe.lua').read_text())
        self.adapter = factory(self.mock['env'])

    def test_capture_counts_duplicate_across_courts(self):
        self.mock['duplicate']()
        snapshot = self.adapter.capture(self.config)
        self.assertIsNone(snapshot['error'])
        key = self.config['characters'][2]['template']
        self.assertEqual(len(snapshot['characters'][key]), 2)

    def test_query_error_reported_not_treated_as_success(self):
        self.mock['env']['cm']['query_model'] = self.lua.eval('function() error("query unavailable") end')
        snapshot = self.adapter.capture(self.config)
        self.assertIn('query unavailable', snapshot['error'])

    def test_bundled_probe_runs_without_mutation_and_logs_once_per_phase(self):
        run = self.lua.eval('function(source, env) local f=assert(loadstring(source)); setfenv(f,env); f() end')
        run(build_script().decode(), self.mock['env'])
        self.mock['callbacks'][1]()
        self.mock['fire']('FactionTurnStart')
        self.mock['fire']('FactionTurnEnd')
        self.mock['fire']('FactionTurnEnd')
        logs = list(self.mock['logs'].values())
        self.assertEqual(sum('BEGIN phase=' in line for line in logs), 3)
        self.assertEqual(sum('opening_conditions_met=true' in line for line in logs), 3)

    def test_multiplayer_adds_no_probe_listeners(self):
        self.mock['env']['cm']['is_multiplayer'] = self.lua.eval('function() return true end')
        run = self.lua.eval('function(source,env) local f=assert(loadstring(source)); setfenv(f,env); f() end')
        run(build_script().decode(), self.mock['env'])
        self.mock['callbacks'][1]()
        self.assertEqual(len(list(self.mock['listeners'].keys())), 0)


if __name__ == '__main__':
    unittest.main(verbosity=2)
