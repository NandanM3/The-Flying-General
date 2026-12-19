"""Focused local tests for the layered V0.1 Flying General add-on.

Lua runs on Lua 5.1 via Lupa. Engine behavior is mocked: passing tests prove
module rules, guards, ordering, state and packaging only. They do not replace
an actual game launch.
"""
import hashlib
import json
import pathlib
import sys
import tempfile
import unittest

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from audit_pack import index_pack
from build_mvp import (DB_GUID, DB_PATH, DB_ROW, DB_VERSION, SCRIPT_PATH, TABLE,
                       build_artifact, build_script, encode_db, find_collisions)
from build_probe import pack_bytes
from inspect_db import decode, schemas

LU = '3k_main_faction_lu_bu'
DONG = '3k_main_faction_dong_zhuo'
CHIEF = '3k_main_template_historical_lu_bu_hero_fire'
DIAO = '3k_main_template_historical_lady_diao_chan_hero_water'
GAO = '3k_main_template_historical_gao_shun_hero_fire'
INCIDENT = '3k_main_historical_dong_chain_plot_npc_01_incident'
BUNDLE = '3k_dlc04_effect_bundle_free_force'
INDEPENDENCE = 'data_defined_situation_vassal_declares_independence'
STATE_GROUP = 'fgll_190_mvp'
STATE_KEY = 'state'


def lua_list(table):
    return [table[i] for i in range(1, len(table) + 1)]


def lua_compile(lua, source, name):
    compile_fn = lua.eval('function(s, n) local f, e = loadstring(s, n); return f ~= nil, e end')
    return compile_fn(source, name)


class StateCodecTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.codec = self.lua.execute((ROOT / 'src/core/state.lua').read_text())

    def test_new_state_serializes_and_round_trips(self):
        state = self.codec.new(1)
        state['bootstrap_turn'] = 1
        state['reconciled_turn'] = 1
        state['diaochan'] = 'ok'
        state['survival'] = 'ok'
        state['vassalage'] = 'ok'
        state['war'] = 'ok'
        state['incident_count'] = 2
        state['last_incident_turn'] = 6
        state['last_incident_result'] = 'ok'
        raw = self.codec.serialize(state)
        self.assertEqual(
            raw,
            'version=1;bootstrap_turn=1;reconciled_turn=1;diaochan=ok;survival=ok;'
            'vassalage=ok;war=ok;incident_count=2;last_incident_turn=6;'
            'last_incident_result=ok')
        result = self.codec.parse(raw, 1)
        parsed, ok = result[0], result[1]
        self.assertTrue(ok)
        self.assertEqual(parsed['version'], 1)
        self.assertEqual(parsed['diaochan'], 'ok')
        self.assertEqual(parsed['survival'], 'ok')
        self.assertEqual(parsed['vassalage'], 'ok')
        self.assertEqual(parsed['war'], 'ok')
        self.assertEqual(parsed['incident_count'], 2)
        self.assertEqual(parsed['last_incident_result'], 'ok')

    def test_minimal_state_defaults_pending_fields(self):
        raw = self.codec.serialize(self.codec.new(1))
        self.assertEqual(raw, 'version=1;diaochan=pending;survival=pending;'
                              'vassalage=pending;war=pending;incident_count=0')
        result = self.codec.parse('version=1', 1)
        parsed, ok = result[0], result[1]
        self.assertTrue(ok)
        self.assertEqual(parsed['diaochan'], 'pending')
        self.assertEqual(parsed['survival'], 'pending')
        self.assertEqual(parsed['vassalage'], 'pending')
        self.assertEqual(parsed['war'], 'pending')
        self.assertEqual(parsed['incident_count'], 0)

    def test_missing_fields_migrate_when_current_version_is_newer(self):
        result = self.codec.parse('version=1;diaochan=ok', 2)
        parsed, ok = result[0], result[1]
        self.assertTrue(ok)
        self.assertEqual(parsed['version'], 2)
        self.assertEqual(parsed['diaochan'], 'ok')
        self.assertEqual(parsed['survival'], 'pending')

    def test_corrupt_or_future_state_fails_closed(self):
        cases = {
            '': 'state_corrupt:empty',
            'bogus': 'state_corrupt:token',
            'version=1;diaochan=ok;diaochan=blocked': 'state_corrupt:duplicate:diaochan',
            'version=1;diaochan': 'state_corrupt:token',
            'version=1;diaochan=maybe': 'state_corrupt:value:diaochan',
            'version=1;incident_count=-1': 'state_corrupt:number:incident_count',
            'version=1;unknown=ok': 'state_corrupt:unknown_field:unknown',
            'version=0;diaochan=ok': 'state_corrupt:version',
            'version=2;diaochan=ok': 'state_future_version:2',
        }
        for raw, expected in cases.items():
            result = self.codec.parse(raw, 1)
            self.assertIsNone(result[0], raw)
            self.assertFalse(result[1], raw)
            self.assertEqual(result[2], expected, raw)
        bad_current = self.codec.parse('version=1', 0)
        self.assertFalse(bad_current[1])
        self.assertEqual(bad_current[2], 'state_current_version_invalid')

    def test_serialize_rejects_invalid_values(self):
        state = self.codec.new(1)
        state['survival'] = 'yes'
        result = self.codec.serialize(state)
        self.assertIsNone(result[0])
        self.assertEqual(result[1], 'state_field_invalid:survival')
        state = self.codec.new(1)
        state['incident_count'] = -2
        result = self.codec.serialize(state)
        self.assertIsNone(result[0])
        self.assertEqual(result[1], 'state_field_invalid:incident_count')
        result = self.codec.serialize('not a table')
        self.assertIsNone(result[0])
        self.assertEqual(result[1], 'state_not_table')


class CharacterGuardTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.guard = self.lua.execute((ROOT / 'src/systems/character_guard.lua').read_text())

    def entry(self, value):
        if value is None:
            return None
        return self.lua.table_from(value, recursive=True)

    def plan(self, faction, entry, allow_create):
        return self.guard.plan(faction, self.entry(entry), allow_create)

    def test_plans_for_unrelated_faction_keys(self):
        target = 'test_faction'
        result = self.plan(target, {'living': []}, True)
        self.assertEqual(result['action'], 'create')
        result = self.plan(target, {'living': [
            {'cqi': 11, 'faction': 'other_faction'}]}, False)
        self.assertEqual(result['action'], 'move')
        self.assertEqual(result['cqi'], 11)
        self.assertEqual(result['from'], 'other_faction')
        result = self.plan(target, {'living': [
            {'cqi': 11, 'faction': target}]}, False)
        self.assertEqual(result['action'], 'none')
        self.assertEqual(result['reason'], 'already_in_faction')

    def test_blocks_duplicate_even_when_one_is_in_target(self):
        result = self.plan('test_faction', {'living': [
            {'cqi': 1, 'faction': 'test_faction'},
            {'cqi': 2, 'faction': 'other'}]}, True)
        self.assertEqual(result['action'], 'block')
        self.assertEqual(result['reason'], 'duplicate_character')
        self.assertEqual(result['matches'], 2)

    def test_blocks_dead_template_scan_mismatch_and_missing(self):
        result = self.plan('test_faction',
            {'living': [], 'template_exists': True, 'template_dead': True}, True)
        self.assertEqual(result['reason'], 'template_dead')
        result = self.plan('test_faction',
            {'living': [], 'template_exists': True, 'template_dead': False}, True)
        self.assertEqual(result['reason'], 'template_scan_mismatch')
        result = self.plan('test_faction',
            {'living': [], 'template_exists': False}, False)
        self.assertEqual(result['reason'], 'missing_character')
        result = self.plan('test_faction', {'living': []}, False)
        self.assertEqual(result['reason'], 'missing_character')

    def test_missing_scan_or_invalid_target_blocks(self):
        self.assertEqual(self.plan('', {'living': []}, True)['reason'],
                         'invalid_target_faction')
        self.assertEqual(self.plan('test_faction', None, True)['reason'],
                         'missing_character_scan')
        self.assertEqual(self.plan('test_faction', {'living': []}, True)['action'],
                         'create')


class DiplomacyReconcileTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.module = self.lua.execute(
            (ROOT / 'src/systems/diplomacy_reconcile.lua').read_text())
        self.spec = {'target': 'test_vassal', 'enemy': 'test_master',
                     'independence_deal': 'test_independence'}

    def snapshot(self, master='test_master', at_war=False):
        return self.lua.table_from({
            'target': {'exists': True, 'dead': False},
            'enemy': {'exists': True, 'dead': False},
            'diplomacy': {'vassal_master': master, 'at_war': at_war},
        }, recursive=True)

    def plan(self, snapshot, spec=None):
        return self.module.plan(self.lua.table_from(spec or self.spec, recursive=True),
                                snapshot)

    def test_vassal_at_peace_breaks_then_declares_war(self):
        result = self.plan(self.snapshot())
        self.assertTrue(result['ready'])
        steps = lua_list(result['steps'])
        self.assertEqual([s['action'] for s in steps], ['break_vassalage', 'declare_war'])
        self.assertEqual(steps[0]['primary'], 'test_vassal')
        self.assertEqual(steps[0]['target'], 'test_master')
        self.assertEqual(steps[0]['deal'], 'test_independence')
        self.assertEqual(steps[1]['primary'], 'test_vassal')
        self.assertEqual(steps[1]['target'], 'test_master')

    def test_vassal_already_at_war_only_breaks_vassalage(self):
        steps = lua_list(self.plan(self.snapshot(at_war=True))['steps'])
        self.assertEqual([s['action'] for s in steps], ['break_vassalage'])

    def test_independent_at_peace_only_declares_war(self):
        steps = lua_list(self.plan(self.snapshot(master=None))['steps'])
        self.assertEqual([s['action'] for s in steps], ['declare_war'])

    def test_independent_and_at_war_needs_no_steps(self):
        result = self.plan(self.snapshot(master=None, at_war=True))
        self.assertTrue(result['ready'])
        self.assertEqual(len(lua_list(result['steps'])), 0)
        self.assertEqual(len(lua_list(result['blockers'])), 0)

    def test_breaks_configured_master_then_declares_war_on_distinct_enemy(self):
        spec = dict(self.spec, enemy='dong_zhuo', independence_target='yuan_shao')
        snapshot = self.lua.table_from({
            'target': {'exists': True, 'dead': False},
            'enemy': {'exists': True, 'dead': False},
            'diplomacy': {'vassal_master': 'yuan_shao', 'at_war': False},
        }, recursive=True)
        steps = lua_list(self.plan(snapshot, spec)['steps'])
        self.assertEqual([s['action'] for s in steps], ['break_vassalage', 'declare_war'])
        self.assertEqual(steps[0]['target'], 'yuan_shao')
        self.assertEqual(steps[1]['target'], 'dong_zhuo')

    def test_separate_master_plan_still_blocks_an_unexpected_master(self):
        spec = dict(self.spec, enemy='dong_zhuo', independence_target='yuan_shao')
        snapshot = self.lua.table_from({
            'target': {'exists': True, 'dead': False},
            'enemy': {'exists': True, 'dead': False},
            'diplomacy': {'vassal_master': 'other_master', 'at_war': False},
        }, recursive=True)
        result = self.plan(snapshot, spec)
        self.assertFalse(result['ready'])
        self.assertIn('unexpected_vassal_master:other_master', lua_list(result['blockers']))

    def test_blockers_prevent_any_plan(self):
        cases = [
            (self.snapshot(master='other_master'), 'unexpected_vassal_master:other_master'),
            (self.snapshot(master='test_vassal'), 'vassal_master_is_self'),
            (self.lua.table_from({
                'target': {'exists': False}, 'enemy': {'exists': True, 'dead': False},
                'diplomacy': {'vassal_master': None, 'at_war': True}}),
             'target_missing'),
            (self.lua.table_from({
                'target': {'exists': True, 'dead': False},
                'enemy': {'exists': True, 'dead': True},
                'diplomacy': {'vassal_master': None, 'at_war': True}}),
             'enemy_dead'),
            (self.lua.table_from({
                'target': {'exists': True, 'dead': False},
                'enemy': {'exists': True, 'dead': False}}),
             'diplomacy_snapshot_missing'),
            (self.snapshot(master=None, at_war=None), 'war_status_unknown'),
        ]
        for snapshot, expected in cases:
            result = self.plan(snapshot)
            self.assertFalse(result['ready'], expected)
            self.assertIn(expected, lua_list(result['blockers']))
        spec = dict(self.spec)
        del spec['independence_deal']
        result = self.module.plan(self.lua.table_from(spec, recursive=True),
                                  self.snapshot())
        self.assertFalse(result['ready'])
        self.assertIn('independence_deal_missing', lua_list(result['blockers']))


class LandlessSurvivalTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.module = self.lua.execute(
            (ROOT / 'src/systems/landless_survival.lua').read_text())
        self.spec = {'bundle': 'test_free_force', 'duration': -1,
                     'apply_if_missing': True}

    def snapshot(self, regions=0, bundle=False):
        return self.lua.table_from({
            'target': {'exists': True, 'dead': False, 'regions': regions,
                       'regionless_bundle': bundle},
        }, recursive=True)

    def test_missing_bundle_plans_apply_for_zero_region_faction(self):
        plan = self.module.plan(self.lua.table_from(self.spec, recursive=True),
                                self.snapshot(bundle=False))
        self.assertTrue(plan['ready'])
        self.assertEqual(plan['action'], 'apply')
        self.assertEqual(plan['bundle'], 'test_free_force')
        self.assertEqual(plan['duration'], -1)

    def test_present_bundle_plans_no_action(self):
        plan = self.module.plan(self.lua.table_from(self.spec, recursive=True),
                                self.snapshot(bundle=True))
        self.assertTrue(plan['ready'])
        self.assertEqual(plan['action'], 'none')
        self.assertEqual(plan['reason'], 'bundle_present')

    def test_region_owner_and_missing_spec_block(self):
        plan = self.module.plan(self.lua.table_from(self.spec, recursive=True),
                                self.snapshot(regions=1, bundle=True))
        self.assertFalse(plan['ready'])
        self.assertEqual(plan['action'], 'block')
        self.assertIn('target_has_settlements', lua_list(plan['blockers']))
        spec = dict(self.spec)
        spec['apply_if_missing'] = False
        plan = self.module.plan(self.lua.table_from(spec, recursive=True),
                                self.snapshot(bundle=False))
        self.assertFalse(plan['ready'])
        self.assertIn('regionless_bundle_missing', lua_list(plan['blockers']))
        plan = self.module.plan(self.lua.table_from({'bundle': ''}, recursive=True),
                                self.snapshot(bundle=True))
        self.assertFalse(plan['ready'])
        self.assertIn('survival_bundle_missing', lua_list(plan['blockers']))

    def test_evaluate_requires_zero_regions_and_active_bundle(self):
        spec = self.lua.table_from(self.spec, recursive=True)
        ok = self.module.evaluate(spec, self.snapshot(bundle=True))
        self.assertTrue(ok['ready'])
        for snapshot, expected in [
            (self.snapshot(bundle=False), 'regionless_bundle_missing'),
            (self.snapshot(regions=2, bundle=True), 'target_has_settlements'),
            (self.lua.table_from({'target': {'exists': False}}), 'target_missing'),
        ]:
            result = self.module.evaluate(spec, snapshot)
            self.assertFalse(result['ready'])
            self.assertIn(expected, lua_list(result['blockers']))
        error_snapshot = self.lua.table_from({'error': 'query failed'})
        result = self.module.evaluate(spec, error_snapshot)
        self.assertFalse(result['ready'])


class StartGuardTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.module = self.lua.execute((ROOT / 'src/systems/start_guard.lua').read_text())
        self.config = self.lua.table_from({
            'faction': 'test_faction',
            'enemy': 'test_enemy',
            'mvp': {
                'survival': {'require_at_start': True},
                'opening': {'require_zero_regions': True, 'min_forces': 1,
                            'require_at_war_with_enemy': True},
                'characters': [
                    {'role': 'leader', 'template': 'test_leader',
                     'bootstrap_required': True, 'require_leader': True},
                    {'role': 'companion', 'template': 'test_companion',
                     'bootstrap_required': False},
                    {'role': 'lieutenant', 'template': 'test_lieutenant',
                     'bootstrap_required': True, 'require_force': True},
                ],
            },
        }, recursive=True)

    def snapshot(self):
        return self.lua.table_from({
            'target': {'exists': True, 'dead': False, 'is_human': True,
                       'regions': 0, 'forces': 1, 'leader': 1,
                       'regionless_bundle': True},
            'enemy': {'exists': True, 'dead': False},
            'diplomacy': {'vassal_master': 'test_enemy', 'at_war': True},
            'characters': {
                'test_leader': {'living': [
                    {'cqi': 1, 'faction': 'test_faction', 'is_leader': True}]},
                'test_companion': {'living': [
                    {'cqi': 2, 'faction': 'test_faction'}]},
                'test_lieutenant': {'living': [
                    {'cqi': 3, 'faction': 'test_faction', 'force': 8}]},
            },
        }, recursive=True)

    def test_preflight_accepts_post_190e_state_without_companion(self):
        snapshot = self.snapshot()
        snapshot['characters']['test_companion']['living'] = self.lua.table_from([])
        result = self.module.preflight(self.config, snapshot)
        self.assertTrue(result['ready'])
        self.assertEqual(len(lua_list(result['blockers'])), 0)

    def test_preflight_blocks_missing_army_or_leader_mismatch(self):
        snapshot = self.snapshot()
        snapshot['characters']['test_lieutenant']['living'][1]['force'] = None
        result = self.module.preflight(self.config, snapshot)
        self.assertFalse(result['ready'])
        self.assertIn('lieutenant:not_deployed', lua_list(result['blockers']))

        snapshot = self.snapshot()
        snapshot['characters']['test_leader']['living'][1]['is_leader'] = False
        result = self.module.preflight(self.config, snapshot)
        self.assertFalse(result['ready'])
        self.assertIn('leader:not_faction_leader', lua_list(result['blockers']))

        snapshot = self.snapshot()
        snapshot['target']['leader'] = 99
        result = self.module.preflight(self.config, snapshot)
        self.assertIn('leader:leader_cqi_mismatch', lua_list(result['blockers']))

        snapshot = self.snapshot()
        snapshot['enemy']['dead'] = True
        snapshot['target']['is_human'] = False
        result = self.module.preflight(self.config, snapshot)
        self.assertIn('enemy_dead', lua_list(result['blockers']))
        self.assertIn('target_not_human', lua_list(result['blockers']))

    def test_evaluate_requires_opening_survival_and_unique_companion(self):
        good = self.module.evaluate(self.config, self.snapshot())
        self.assertTrue(good['ready'])

        cases = [
            (lambda s: s['target'].__setitem__('regions', 1), 'target_has_settlements'),
            (lambda s: s['target'].__setitem__('forces', 0), 'expected_at_least_forces:1'),
            (lambda s: s['target'].__setitem__('regionless_bundle', False),
             'regionless_bundle_missing'),
            (lambda s: s['diplomacy'].__setitem__('at_war', False),
             'required_war_not_confirmed'),
            (lambda s: s['characters']['test_companion'].__setitem__(
                'living', self.lua.table_from([
                    {'cqi': 2, 'faction': 'test_faction'},
                    {'cqi': 4, 'faction': 'test_enemy'},
                ], recursive=True)),
             'companion:expected_one_living_character:2'),
            (lambda s: s['characters']['test_companion']['living'][1].__setitem__(
                'faction', 'test_enemy'), 'companion:wrong_faction'),
        ]
        for mutate, expected in cases:
            snapshot = self.snapshot()
            mutate(snapshot)
            result = self.module.evaluate(self.config, snapshot)
            self.assertFalse(result['ready'], expected)
            self.assertIn(expected, lua_list(result['blockers']))


class AdapterTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.mock = self.lua.execute((ROOT / 'tests/mock_mvp_campaign.lua').read_text())
        self.config = self.lua.execute(
            (ROOT / 'src/campaigns/flying_general/config.lua').read_text())
        factory = self.lua.execute(
            (ROOT / 'src/adapters/three_kingdoms_mvp.lua').read_text())
        self.adapter = factory(self.mock['env'])

    def snapshot(self):
        return self.adapter.snapshot(self.config)

    def test_session_and_snapshot_capture_expected_shape(self):
        session = self.adapter.session(self.config)
        self.assertEqual(session['campaign'], '3k_main_campaign_map')
        self.assertEqual(session['turn'], 1)
        self.assertFalse(session['multiplayer'])
        self.assertEqual(session['local_faction'], LU)
        snapshot = self.snapshot()
        self.assertIsNone(snapshot['error'])
        self.assertTrue(snapshot['target']['exists'])
        self.assertTrue(snapshot['target']['is_human'])
        self.assertEqual(snapshot['target']['regions'], 0)
        self.assertEqual(snapshot['target']['forces'], 1)
        self.assertEqual(snapshot['target']['leader'], 1)
        self.assertFalse(snapshot['target']['regionless_bundle'])
        self.assertEqual(snapshot['diplomacy']['vassal_master'], DONG)
        self.assertFalse(snapshot['diplomacy']['at_war'])
        chief = snapshot['characters'][CHIEF]['living'][1]
        self.assertEqual(chief['cqi'], 1)
        self.assertTrue(chief['is_leader'])
        lieutenant = snapshot['characters'][GAO]['living'][1]
        self.assertEqual(lieutenant['force'], 8)
        companion = snapshot['characters'][DIAO]
        self.assertEqual(len(lua_list(companion['living'])), 0)
        self.assertFalse(companion['template_exists'])
        self.assertFalse(companion['template_dead'])

    def test_snapshot_counts_duplicates_and_dead_templates(self):
        self.mock['add_character']({'cqi': 20, 'template': DIAO, 'faction': LU})
        self.mock['add_character']({'cqi': 21, 'template': DIAO, 'faction': DONG})
        living = lua_list(self.snapshot()['characters'][DIAO]['living'])
        self.assertEqual(len(living), 2)
        self.assertEqual({c['faction'] for c in living}, {LU, DONG})
        self.mock['set_dead'](20, True)
        self.mock['set_dead'](21, True)
        companion = self.snapshot()['characters'][DIAO]
        self.assertEqual(len(lua_list(companion['living'])), 0)
        self.assertTrue(companion['template_exists'])
        self.assertTrue(companion['template_dead'])

    def test_snapshot_query_error_is_reported(self):
        cm = self.mock['env']['cm']
        cm['query_model'] = self.lua.eval('function() error("query unavailable") end')
        snapshot = self.snapshot()
        self.assertIn('query unavailable', snapshot['error'])

    def test_saved_state_uses_key_value_group_order(self):
        self.adapter.save_state(self.config, 'version=1;diaochan=ok')
        self.assertTrue(self.mock['has_saved'](STATE_GROUP, STATE_KEY))
        self.assertFalse(self.mock['has_saved'](STATE_KEY, STATE_GROUP))
        self.assertEqual(self.mock['get_saved'](STATE_GROUP, STATE_KEY),
                         'version=1;diaochan=ok')
        info = self.adapter.load_state(self.config)
        self.assertTrue(info['exists'])
        self.assertEqual(info['raw'], 'version=1;diaochan=ok')
        cm = self.mock['env']['cm']
        cm['set_saved_value'](cm, STATE_KEY, 123, STATE_GROUP)
        info = self.adapter.load_state(self.config)
        self.assertTrue(info['exists'])
        self.assertEqual(info['invalid'], 'number')

    def test_saved_state_absent_and_corrupt_container_reported(self):
        info = self.adapter.load_state(self.config)
        self.assertFalse(info['exists'])
        cm = self.mock['env']['cm']
        cm['saved_value_exists'] = self.lua.eval(
            'function() error("store unavailable") end')
        info = self.adapter.load_state(self.config)
        self.assertIn('store unavailable', info['error'])

    def test_move_and_create_character_boundaries(self):
        self.mock['add_character']({'cqi': 20, 'template': DIAO, 'faction': DONG})
        ok, detail = self.adapter.move_character(self.config, DIAO)
        self.assertTrue(ok, detail)
        self.assertEqual(self.mock['template_faction'](DIAO), LU)
        moves = lua_list(self.mock['move_calls'])
        self.assertEqual(moves[-1]['from'], DONG)
        self.assertEqual(moves[-1]['to'], LU)

        ok, detail = self.adapter.create_character(
            self.config, self.lua.table_from({
                'template': 'test_created_template', 'subtype': '3k_general_water',
            }, recursive=True))
        self.assertTrue(ok, detail)
        self.assertEqual(self.mock['template_faction']('test_created_template'), LU)
        created = lua_list(self.mock['create_calls'])[-1]
        self.assertEqual(created['category'], 'general')
        self.assertEqual(created['subtype'], '3k_general_water')
        self.assertEqual(created['template'], 'test_created_template')
        self.assertTrue(created['adult'])

        ok, detail = self.adapter.move_character(self.config, 'missing_template')
        self.assertFalse(ok)
        self.assertIn('character_missing', detail)
        self.assertFalse(self.adapter.move_character(self.config, 'missing_template')[0])

    def test_effect_bundle_application_uses_190e_bundle_call(self):
        ok, detail = self.adapter.apply_effect_bundle(
            self.config, self.lua.table_from({'bundle': BUNDLE, 'duration': -1},
                                             recursive=True))
        self.assertTrue(ok, detail)
        call = lua_list(self.mock['bundle_calls'])[-1]
        self.assertEqual(call['action'], 'apply')
        self.assertEqual(call['faction'], LU)
        self.assertEqual(call['bundle'], BUNDLE)
        self.assertEqual(call['duration'], -1)
        self.assertTrue(self.snapshot()['target']['regionless_bundle'])
        self.mock['options']['allow_bundle'] = False
        # Simulate a failed apply by clearing the bundle and making the mock reject it.
        self.mock['factions'][LU]['bundles'][BUNDLE] = None
        snapped = self.snapshot()
        self.assertFalse(snapped['target']['regionless_bundle'])

    def test_break_vassalage_and_declare_war_calls(self):
        step = self.lua.table_from({
            'action': 'break_vassalage', 'primary': LU, 'target': DONG,
            'deal': INDEPENDENCE}, recursive=True)
        ok, detail = self.adapter.break_vassalage(self.config, step)
        self.assertTrue(ok, detail)
        self.assertIsNone(self.mock['vassal_of'][LU])
        deal = lua_list(self.mock['deal_calls'])[-1]
        self.assertEqual(deal['primary'], LU)
        self.assertEqual(deal['target'], DONG)
        self.assertEqual(deal['deal'], INDEPENDENCE)
        self.assertTrue(deal['silent'])

        war_step = self.lua.table_from({
            'action': 'declare_war', 'primary': LU, 'target': DONG}, recursive=True)
        ok, detail = self.adapter.declare_war(self.config, war_step)
        self.assertTrue(ok, detail)
        self.assertTrue(self.mock['war_pairs'][LU + '|' + DONG])
        call = lua_list(self.mock['war_calls'])[-1]
        self.assertEqual(call['primary'], LU)
        self.assertEqual(call['target'], DONG)
        self.assertTrue(call['silent'])

    def test_diplomacy_failure_results_are_false_not_silent_success(self):
        step = self.lua.table_from({
            'primary': LU, 'target': DONG, 'deal': INDEPENDENCE}, recursive=True)
        self.mock['options']['allow_break'] = False
        ok, detail = self.adapter.break_vassalage(self.config, step)
        self.assertFalse(ok)
        self.assertEqual(detail, 'deal_not_applied')
        self.assertEqual(self.mock['vassal_of'][LU], DONG)
        self.mock['options']['allow_war'] = False
        war_step = self.lua.table_from({'primary': LU, 'target': DONG}, recursive=True)
        ok, detail = self.adapter.declare_war(self.config, war_step)
        self.assertFalse(ok)
        self.assertEqual(detail, 'war_deal_not_applied')
        self.mock['env']['diplomacy_manager']['force_declare_war'] = self.lua.eval(
            'function() error("diplomacy unavailable") end')
        ok, detail = self.adapter.declare_war(self.config, war_step)
        self.assertFalse(ok)
        self.assertIn('diplomacy unavailable', detail)


class MvpRuntimeTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.mock = self.lua.execute((ROOT / 'tests/mock_mvp_campaign.lua').read_text())
        self.config = self.lua.execute(
            (ROOT / 'src/campaigns/flying_general/config.lua').read_text())
        self.script = build_script().decode()
        self.runner = self.lua.eval(
            'function(source, env) local f = assert(loadstring(source)); setfenv(f, env); f() end')

    def load_script(self):
        self.runner(self.script, self.mock['env'])

    def logs(self):
        return [str(x) for x in lua_list(self.mock['logs'])]

    def state_raw(self):
        return self.mock['get_saved'](STATE_GROUP, STATE_KEY)

    def arm_turn_one(self):
        self.load_script()
        self.mock['run_first_tick_callbacks']()
        self.mock['fire_turn_start'](LU, 1)
        self.assertEqual(self.mock['pending_callbacks'](), 1)
        self.mock['run_next_callback']()

    def test_opening_bootstrap_creates_diaochan_survival_independence_and_war(self):
        self.arm_turn_one()
        logs = self.logs()
        joined = '\n'.join(logs)
        self.assertIn('BEGIN bootstrap reason=turn_start turn=1', joined)
        self.assertIn('STEP companion action=create ok=true result=created', joined)
        self.assertIn('STEP survival action=apply applied=true', joined)
        self.assertIn('STEP break_vassalage applied=true', joined)
        self.assertIn('STEP declare_war applied=true', joined)
        self.assertIn('END bootstrap', joined)
        self.assertIn('ready=true', logs[-1])

        self.assertEqual(self.mock['count_template'](DIAO), 1)
        self.assertEqual(self.mock['template_faction'](DIAO), LU)
        self.assertIsNone(self.mock['vassal_of'][LU])
        self.assertTrue(self.mock['war_pairs'][LU + '|' + DONG])
        bundles = self.mock['factions'][LU]['bundles']
        self.assertIsNotNone(bundles[BUNDLE])

        bundle_call = lua_list(self.mock['bundle_calls'])[-1]
        self.assertEqual(bundle_call['action'], 'apply')
        self.assertEqual(bundle_call['faction'], LU)
        self.assertEqual(bundle_call['bundle'], BUNDLE)
        self.assertEqual(bundle_call['duration'], -1)
        deal_call = lua_list(self.mock['deal_calls'])[-1]
        self.assertEqual(deal_call['primary'], LU)
        self.assertEqual(deal_call['target'], DONG)
        self.assertEqual(deal_call['deal'], INDEPENDENCE)
        self.assertTrue(deal_call['silent'])
        war_call = lua_list(self.mock['war_calls'])[-1]
        self.assertEqual(war_call['primary'], LU)
        self.assertEqual(war_call['target'], DONG)
        self.assertTrue(war_call['silent'])

        expected_state = ('version=1;bootstrap_turn=1;reconciled_turn=1;diaochan=ok;'
                          'survival=ok;vassalage=ok;war=ok;incident_count=0')
        self.assertEqual(self.state_raw(), expected_state)
        self.assertTrue(self.mock['has_saved'](STATE_GROUP, STATE_KEY))
        self.assertFalse(self.mock['has_saved'](STATE_KEY, STATE_GROUP))

        # Post-bootstrap verification is read-only.
        self.assertEqual(self.mock['pending_callbacks'](), 1)
        self.mock['run_all_callbacks']()
        joined = '\n'.join(self.logs())
        self.assertIn('VERIFY reason=post_bootstrap turn=1', joined)
        self.assertIn('opening_ready=true', joined)
        self.assertNotIn('BLOCKER', joined)
        self.assertEqual(self.state_raw(), expected_state)
        self.assertEqual(len(lua_list(self.mock['deal_calls'])), 1)
        self.assertEqual(len(lua_list(self.mock['war_calls'])), 1)
        self.assertEqual(len(lua_list(self.mock['bundle_calls'])), 1)
        self.assertEqual(len(lua_list(self.mock['create_calls'])), 1)
        self.assertEqual(len(lua_list(self.mock['move_calls'])), 0)

    def test_companion_existing_in_dong_zhuo_is_moved_without_creation(self):
        self.mock['add_character']({'cqi': 20, 'template': DIAO, 'faction': DONG})
        self.arm_turn_one()
        self.assertIn('STEP companion action=move ok=true result=moved', '\n'.join(self.logs()))
        self.assertEqual(self.mock['count_template'](DIAO), 1)
        self.assertEqual(self.mock['template_faction'](DIAO), LU)
        move = lua_list(self.mock['move_calls'])[-1]
        self.assertEqual(move['from'], DONG)
        self.assertEqual(move['to'], LU)
        self.assertEqual(len(lua_list(self.mock['create_calls'])), 0)
        self.assertIn('diaochan=ok', self.state_raw())

    def test_companion_already_in_lu_bu_is_left_alone(self):
        self.mock['add_character']({'cqi': 20, 'template': DIAO, 'faction': LU})
        self.arm_turn_one()
        self.assertIn('STEP companion action=none ok=true result=already_in_faction',
                      '\n'.join(self.logs()))
        self.assertEqual(len(lua_list(self.mock['move_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['create_calls'])), 0)

    def test_existing_survival_bundle_is_not_reapplied(self):
        self.mock['factions'][LU]['bundles'][BUNDLE] = -1
        self.arm_turn_one()
        self.assertIn('STEP survival action=none bundle=bundle_present',
                      '\n'.join(self.logs()))
        self.assertEqual(len(lua_list(self.mock['bundle_calls'])), 0)
        self.assertIn('survival=ok', self.state_raw())

    def test_duplicate_diaochan_blocks_preflight_without_mutation_or_state(self):
        self.mock['add_character']({'cqi': 20, 'template': DIAO, 'faction': LU})
        self.mock['add_character']({'cqi': 21, 'template': DIAO, 'faction': DONG})
        self.arm_turn_one()
        joined = '\n'.join(self.logs())
        self.assertIn('BLOCKER preflight companion:duplicate_character', joined)
        self.assertIn('END bootstrap applied=false ready=false', joined)
        self.assertEqual(self.mock['template_faction'](DIAO), LU)
        self.assertEqual(self.mock['count_template'](DIAO), 2)
        self.assertEqual(self.mock['vassal_of'][LU], DONG)
        self.assertFalse(self.mock['war_pairs'][LU + '|' + DONG])
        self.assertEqual(len(lua_list(self.mock['deal_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['war_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['bundle_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['move_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['create_calls'])), 0)
        self.assertFalse(self.mock['has_saved'](STATE_GROUP, STATE_KEY))

    def test_dead_diaochan_template_blocks_preflight_without_resurrection(self):
        self.mock['add_character']({'cqi': 20, 'template': DIAO, 'faction': LU,
                                    'dead': True})
        self.arm_turn_one()
        joined = '\n'.join(self.logs())
        self.assertIn('BLOCKER preflight companion:template_dead', joined)
        self.assertEqual(self.mock['count_template'](DIAO), 0)
        self.assertEqual(self.mock['vassal_of'][LU], DONG)
        self.assertFalse(self.mock['war_pairs'][LU + '|' + DONG])
        self.assertEqual(len(lua_list(self.mock['create_calls'])), 0)
        self.assertFalse(self.mock['has_saved'](STATE_GROUP, STATE_KEY))

    def test_missing_army_blocks_preflight_without_mutation_or_state(self):
        self.mock['set_template_force'](GAO, False, None)
        self.arm_turn_one()
        joined = '\n'.join(self.logs())
        self.assertIn('BLOCKER preflight lieutenant:not_deployed', joined)
        self.assertIn('END bootstrap applied=false ready=false', joined)
        self.assertEqual(self.mock['vassal_of'][LU], DONG)
        self.assertFalse(self.mock['war_pairs'][LU + '|' + DONG])
        self.assertEqual(self.mock['count_template'](DIAO), 0)
        self.assertEqual(len(lua_list(self.mock['bundle_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['deal_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['war_calls'])), 0)
        self.assertFalse(self.mock['has_saved'](STATE_GROUP, STATE_KEY))

    def test_owning_settlements_blocks_preflight(self):
        self.mock['set_regions'](LU, 1)
        self.arm_turn_one()
        joined = '\n'.join(self.logs())
        self.assertIn('BLOCKER preflight target_has_settlements', joined)
        self.assertEqual(len(lua_list(self.mock['bundle_calls'])), 0)
        self.assertEqual(self.mock['vassal_of'][LU], DONG)
        self.assertFalse(self.mock['has_saved'](STATE_GROUP, STATE_KEY))

    def test_break_failure_does_not_declare_war_and_persists_blocked_state(self):
        self.mock['options']['allow_break'] = False
        self.arm_turn_one()
        joined = '\n'.join(self.logs())
        self.assertIn('STEP break_vassalage applied=false detail=deal_not_applied', joined)
        self.assertIn('BLOCKER vassalage_not_broken', joined)
        self.assertEqual(len(lua_list(self.mock['war_calls'])), 0)
        self.assertEqual(self.mock['vassal_of'][LU], DONG)
        self.assertFalse(self.mock['war_pairs'][LU + '|' + DONG])
        state = self.state_raw()
        self.assertIn('diaochan=ok', state)
        self.assertIn('survival=ok', state)
        self.assertIn('vassalage=blocked', state)
        self.assertIn('war=blocked', state)
        self.assertTrue(self.logs()[-1].endswith('ready=false'))

    def test_break_reports_true_but_vassalage_remains_blocks_war(self):
        self.mock['options']['break_ignores_effect'] = True
        self.arm_turn_one()
        joined = '\n'.join(self.logs())
        self.assertIn('STEP break_vassalage applied=true', joined)
        self.assertIn('BLOCKER vassalage_not_broken', joined)
        self.assertEqual(len(lua_list(self.mock['war_calls'])), 0)
        self.assertEqual(self.mock['vassal_of'][LU], DONG)
        self.assertIn('vassalage=blocked', self.state_raw())

    def test_war_failure_marks_state_blocked(self):
        self.mock['options']['allow_war'] = False
        self.arm_turn_one()
        joined = '\n'.join(self.logs())
        self.assertIn('STEP declare_war applied=false detail=war_deal_not_applied', joined)
        self.assertIn('BLOCKER war_not_confirmed', joined)
        state = self.state_raw()
        self.assertIn('vassalage=ok', state)
        self.assertIn('war=blocked', state)
        self.assertTrue(self.logs()[-1].endswith('ready=false'))

    def test_already_at_war_only_breaks_vassalage(self):
        self.mock['war_pairs'][LU + '|' + DONG] = True
        self.arm_turn_one()
        self.assertEqual(len(lua_list(self.mock['deal_calls'])), 1)
        self.assertEqual(len(lua_list(self.mock['war_calls'])), 0)
        state = self.state_raw()
        self.assertIn('vassalage=ok', state)
        self.assertIn('war=ok', state)
        self.assertTrue(self.logs()[-1].endswith('ready=true'))

    def test_already_independent_and_at_war_makes_no_diplomacy_calls(self):
        self.mock['vassal_of'][LU] = None
        self.mock['war_pairs'][LU + '|' + DONG] = True
        self.arm_turn_one()
        self.assertEqual(len(lua_list(self.mock['deal_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['war_calls'])), 0)
        state = self.state_raw()
        self.assertIn('vassalage=ok', state)
        self.assertIn('war=ok', state)
        self.assertTrue(self.logs()[-1].endswith('ready=true'))

    def test_independent_but_at_peace_declares_war_only(self):
        self.mock['vassal_of'][LU] = None
        self.arm_turn_one()
        self.assertEqual(len(lua_list(self.mock['deal_calls'])), 0)
        self.assertEqual(len(lua_list(self.mock['war_calls'])), 1)
        self.assertIn('vassalage=ok', self.state_raw())
        self.assertIn('war=ok', self.state_raw())

    def test_incident_moves_diaochan_back_to_lu_bu(self):
        self.arm_turn_one()
        self.mock['run_all_callbacks']()
        self.mock['move_template'](DIAO, DONG)
        self.assertEqual(self.mock['template_faction'](DIAO), DONG)
        self.mock['fire_incident'](INCIDENT)
        self.assertEqual(self.mock['pending_callbacks'](), 1)
        delay = self.mock['run_next_callback']()
        self.assertEqual(delay, 0.2)
        self.assertEqual(self.mock['template_faction'](DIAO), LU)
        self.assertEqual(self.mock['count_template'](DIAO), 1)
        joined = '\n'.join(self.logs())
        self.assertIn('INCIDENT retain incident=' + INCIDENT + ' companion=moved', joined)
        self.assertIn('END incident', joined)
        state = self.state_raw()
        self.assertIn('incident_count=1', state)
        self.assertIn('last_incident_turn=1', state)
        self.assertIn('last_incident_result=ok', state)
        self.assertIn('diaochan=ok', state)

    def test_unrelated_incident_is_ignored(self):
        self.arm_turn_one()
        self.mock['run_all_callbacks']()
        self.mock['fire_incident']('some_other_incident')
        self.assertEqual(self.mock['pending_callbacks'](), 0)
        self.assertEqual(len(lua_list(self.mock['move_calls'])), 0)

    def test_incident_does_not_resurrect_dead_diaochan(self):
        self.arm_turn_one()
        self.mock['run_all_callbacks']()
        self.mock['set_dead_by_template'](DIAO, True)
        self.mock['fire_incident'](INCIDENT)
        self.mock['run_all_callbacks']()
        joined = '\n'.join(self.logs())
        self.assertIn('BLOCKER incident_companion_blocked:template_dead', joined)
        state = self.state_raw()
        self.assertIn('incident_count=1', state)
        self.assertIn('last_incident_result=blocked', state)
        self.assertEqual(self.mock['count_template'](DIAO), 0)

    def test_existing_state_turn_one_skips_bootstrap(self):
        self.arm_turn_one()
        self.mock['run_all_callbacks']()
        before_state = self.state_raw()
        before = {
            'deals': len(lua_list(self.mock['deal_calls'])),
            'wars': len(lua_list(self.mock['war_calls'])),
            'move': len(lua_list(self.mock['move_calls'])),
            'create': len(lua_list(self.mock['create_calls'])),
            'bundle': len(lua_list(self.mock['bundle_calls'])),
        }
        self.load_script()
        self.mock['run_first_tick_callbacks']()
        joined = '\n'.join(self.logs())
        self.assertIn('FIRST_TICK existing_state turn=1; verification only', joined)
        self.assertEqual(self.mock['pending_callbacks'](), 1)
        self.mock['fire_turn_start'](LU, 1)
        self.assertEqual(self.mock['pending_callbacks'](), 1)
        self.mock['run_all_callbacks']()
        joined = '\n'.join(self.logs())
        self.assertIn('VERIFY reason=load_existing_state turn=1', joined)
        self.assertEqual(self.state_raw(), before_state)
        self.assertEqual(len(lua_list(self.mock['deal_calls'])), before['deals'])
        self.assertEqual(len(lua_list(self.mock['war_calls'])), before['wars'])
        self.assertEqual(len(lua_list(self.mock['move_calls'])), before['move'])
        self.assertEqual(len(lua_list(self.mock['create_calls'])), before['create'])
        self.assertEqual(len(lua_list(self.mock['bundle_calls'])), before['bundle'])

    def test_reload_after_progress_is_verification_only_and_read_only(self):
        self.arm_turn_one()
        self.mock['run_all_callbacks']()
        before_state = self.state_raw()
        self.mock['state']['turn'] = 2
        self.mock['set_regions'](LU, 2)
        self.mock['factions'][LU]['bundles'][BUNDLE] = None
        self.mock['vassal_of'][LU] = None
        self.mock['war_pairs'][LU + '|' + DONG] = None
        self.load_script()
        self.mock['run_first_tick_callbacks']()
        joined = '\n'.join(self.logs())
        self.assertIn('FIRST_TICK turn=2 loaded campaign; verification only', joined)
        self.mock['run_all_callbacks']()
        joined = '\n'.join(self.logs())
        self.assertIn('VERIFY reason=load_existing_campaign turn=2', joined)
        self.assertIn('VERIFY_NOTE target_has_settlements', joined)
        self.assertIn('VERIFY_NOTE regionless_bundle_missing', joined)
        self.assertNotIn('BLOCKER', joined)
        self.assertEqual(self.state_raw(), before_state)
        self.assertEqual(len(lua_list(self.mock['deal_calls'])), 1)
        self.assertEqual(len(lua_list(self.mock['war_calls'])), 1)
        self.assertEqual(len(lua_list(self.mock['bundle_calls'])), 1)

    def test_guard_skips_wrong_campaign_multiplayer_and_wrong_faction(self):
        scenarios = [
            ('campaign', {'campaign': 'other_campaign'}, 'wrong_campaign:other_campaign'),
            ('multiplayer', {'multiplayer': True}, 'multiplayer_unsupported'),
            ('faction', {'local_faction': DONG}, 'target_not_player:' + DONG),
        ]
        for name, changes, expected in scenarios:
            with self.subTest(name=name):
                lua = LuaRuntime(unpack_returned_tuples=True)
                mock = lua.execute((ROOT / 'tests/mock_mvp_campaign.lua').read_text())
                config = lua.execute(
                    (ROOT / 'src/campaigns/flying_general/config.lua').read_text())
                script = build_script().decode()
                runner = lua.eval(
                    'function(source, env) local f = assert(loadstring(source)); '
                    'setfenv(f, env); f() end')
                for key, value in changes.items():
                    mock['state'][key] = value
                runner(script, mock['env'])
                mock['run_first_tick_callbacks']()
                logs = [str(x) for x in lua_list(mock['logs'])]
                joined = '\n'.join(logs)
                self.assertIn('SKIP first_tick blocker=' + expected, joined)
                self.assertEqual(mock['listener_count'](), 0)
                mock['fire_turn_start'](changes.get('local_faction', LU), 1)
                self.assertEqual(mock['pending_callbacks'](), 0)
                self.assertFalse(mock['has_saved'](STATE_GROUP, STATE_KEY))
                self.assertEqual(len(lua_list(mock['deal_calls'])), 0)
                self.assertEqual(len(lua_list(mock['war_calls'])), 0)
                self.assertEqual(len(lua_list(mock['bundle_calls'])), 0)
                self.assertEqual(config['mvp']['state']['group'], 'fgll_190_mvp')

    def test_corrupt_or_future_saved_state_fails_closed(self):
        for raw, expected in [('bogus', 'state_corrupt:token'),
                              ('version=99;diaochan=ok', 'state_future_version:99')]:
            with self.subTest(raw=raw):
                lua = LuaRuntime(unpack_returned_tuples=True)
                mock = lua.execute((ROOT / 'tests/mock_mvp_campaign.lua').read_text())
                config = lua.execute(
                    (ROOT / 'src/campaigns/flying_general/config.lua').read_text())
                script = build_script().decode()
                runner = lua.eval(
                    'function(source, env) local f = assert(loadstring(source)); '
                    'setfenv(f, env); f() end')
                cm = mock['env']['cm']
                cm['set_saved_value'](cm, STATE_KEY, raw, STATE_GROUP)
                runner(script, mock['env'])
                mock['run_first_tick_callbacks']()
                logs = [str(x) for x in lua_list(mock['logs'])]
                joined = '\n'.join(logs)
                self.assertIn('BLOCKER first_tick_state detail=' + expected, joined)
                mock['fire_turn_start'](LU, 1)
                self.assertEqual(mock['pending_callbacks'](), 0)
                self.assertEqual(len(lua_list(mock['deal_calls'])), 0)
                self.assertEqual(len(lua_list(mock['war_calls'])), 0)
                self.assertEqual(len(lua_list(mock['move_calls'])), 0)
                self.assertEqual(mock['get_saved'](STATE_GROUP, STATE_KEY), raw)
                self.assertIsNotNone(config)

    def test_no_unexpected_global_or_io_usage_in_bundle(self):
        for forbidden in ['io.open', 'io.popen', 'os.execute', 'dofile(', 'loadfile(',
                          'require(']:
            self.assertNotIn(forbidden, self.script)


class MvpBuildTests(unittest.TestCase):
    def test_mvp_bundle_compiles_lua51_and_has_no_io(self):
        lua = LuaRuntime(unpack_returned_tuples=True)
        ok, error = lua_compile(lua, build_script().decode(), SCRIPT_PATH)
        self.assertTrue(ok, error)
        for path in (ROOT / 'src').rglob('*.lua'):
            ok, error = lua_compile(lua, path.read_text(encoding='utf-8'), str(path))
            self.assertTrue(ok, error)
        script = build_script().decode()
        for name in ['fgll_config', 'fgll_state', 'fgll_character_guard',
                     'fgll_diplomacy_reconcile', 'fgll_landless_survival',
                     'fgll_start_guard', 'fgll_mvp_adapter']:
            self.assertIn('local ' + name + ' =', script)
        for forbidden in ['io.open', 'os.execute', 'dofile(', 'loadfile(']:
            self.assertNotIn(forbidden, script)

    def test_db_encoding_round_trips_and_matches_schema(self):
        schema = schemas()[TABLE]
        raw = encode_db(TABLE, DB_VERSION, [DB_ROW], DB_GUID, True)
        self.assertEqual(raw[:4], bytes([253, 254, 252, 255]))
        decoded = decode(raw, schema)
        self.assertEqual(decoded['version'], DB_VERSION)
        self.assertEqual(decoded['guid'], DB_GUID)
        self.assertTrue(decoded['flag'])
        self.assertEqual(decoded['rows'], [DB_ROW])
        self.assertEqual([name for name, _ in decoded['fields']],
                         ['faction', 'active_years_start', 'active_years_end',
                          'sort_order', 'playstyle'])
        self.assertEqual(raw, encode_db(TABLE, DB_VERSION, [DB_ROW], DB_GUID, True))

    @unittest.skipUnless((ROOT / 'audit/190-expanded/pack-index.json').exists(), 'Requires local historical artifacts or proprietary audit data')
    def test_db_encoder_reproduces_190e_gaoganresource_bytes_exactly(self):
        decoded_json = json.loads((ROOT / 'audit/190-expanded/db/frontend_factions_tables/'
                                   'gaoganresource.json').read_text(encoding='utf-8'))
        encoded = encode_db(TABLE, decoded_json['version'], decoded_json['rows'],
                            decoded_json['guid'], decoded_json['flag'])
        pack = ROOT / 'working/190_expanded_all_in_one_epic.pack'
        index = index_pack(pack)
        entry = next(e for e in index['entries']
                     if e['path'] == 'db/frontend_factions_tables/gaoganresource')
        with pack.open('rb') as stream:
            stream.seek(entry['offset'])
            actual = stream.read(entry['size'])
        self.assertEqual(encoded, actual)

    def test_db_encoder_rejects_bad_rows_and_versions(self):
        with self.assertRaises(ValueError):
            encode_db(TABLE, DB_VERSION, [{'faction': 'only'}], DB_GUID, True)
        extra = dict(DB_ROW)
        extra['unexpected'] = 1
        with self.assertRaises(ValueError):
            encode_db(TABLE, DB_VERSION, [extra], DB_GUID, True)
        bad_int = dict(DB_ROW)
        bad_int['active_years_start'] = True
        with self.assertRaises(ValueError):
            encode_db(TABLE, DB_VERSION, [bad_int], DB_GUID, True)
        bad_int = dict(DB_ROW)
        bad_int['sort_order'] = 1.5
        with self.assertRaises(ValueError):
            encode_db(TABLE, DB_VERSION, [bad_int], DB_GUID, True)
        with self.assertRaises(ValueError):
            encode_db(TABLE, 999, [DB_ROW], DB_GUID, True)

    @unittest.skipUnless((ROOT / 'audit/190-expanded/pack-index.json').exists(), 'Requires local historical artifacts or proprietary audit data')
    def test_build_artifact_is_deterministic_isolated_and_round_trips(self):
        files, db = build_artifact()
        self.assertEqual(set(files), {DB_PATH, SCRIPT_PATH})
        files2, db2 = build_artifact()
        self.assertEqual(files, files2)
        self.assertEqual(db, db2)
        self.assertEqual(find_collisions(files.keys()), [])
        packed = pack_bytes(files)
        self.assertEqual(packed, pack_bytes(files2))
        temp_dir = ROOT / 'build/mvp'
        temp_dir.mkdir(parents=True, exist_ok=True)
        handle = tempfile.NamedTemporaryFile(dir=temp_dir, suffix='.pack', delete=False)
        path = pathlib.Path(handle.name)
        handle.close()
        try:
            path.write_bytes(packed)
            indexed = index_pack(path)
            self.assertEqual(
                sorted(e['path'] for e in indexed['entries']),
                sorted([DB_PATH, SCRIPT_PATH]))
            with path.open('rb') as stream:
                for entry in indexed['entries']:
                    stream.seek(entry['offset'])
                    self.assertEqual(stream.read(entry['size']), files[entry['path']])
            decoded = decode(files[DB_PATH], schemas()[TABLE])
            self.assertEqual(decoded['rows'], [DB_ROW])
            self.assertEqual(decoded['rows'][0]['faction'], LU)
            self.assertEqual(decoded['rows'][0]['active_years_start'], 190)
            self.assertEqual(decoded['rows'][0]['active_years_end'], 199)
            self.assertEqual(decoded['rows'][0]['sort_order'], 201)
            self.assertEqual(decoded['rows'][0]['playstyle'], LU)
        finally:
            path.unlink(missing_ok=True)

    def test_build_report_matches_dist_artifact_when_built(self):
        artifact = ROOT / 'dist/fgll_190_mvp.pack'
        report_path = ROOT / 'dist/mvp-build.json'
        if not artifact.exists() or not report_path.exists():
            self.skipTest('dist artifact not built yet')
        report = json.loads(report_path.read_text(encoding='utf-8'))
        digest = hashlib.sha256(artifact.read_bytes()).hexdigest()
        self.assertEqual(report['artifact'], 'fgll_190_mvp.pack')
        self.assertEqual(report['sha256'], digest)
        self.assertEqual(report['bytes'], artifact.stat().st_size)
        self.assertEqual(report['virtual_paths'], sorted([DB_PATH, SCRIPT_PATH]))
        self.assertEqual(report['overrides_190_expanded'], [])
        self.assertFalse(report['runtime_tested'])
        self.assertFalse(report['deployed'])
        indexed = index_pack(artifact)
        self.assertEqual(sorted(e['path'] for e in indexed['entries']),
                         sorted([DB_PATH, SCRIPT_PATH]))


if __name__ == '__main__':
    unittest.main(verbosity=2)
