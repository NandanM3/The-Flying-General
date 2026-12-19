"""V0.2.7 staged opening: independence first, retained army, guarded landless start.

Mocked engine only. setUp reproduces the V0.2.5/V0.2.6 runtime start state
(Lu Bu commanding a Dong Zhuo army, Gao Gan with one region and two armies,
treasury 3000, vassal of Yuan Shao, already at war with Dong Zhuo) and the
runtime absence of MODIFY_CHARACTER:default_force_orientation_angle. Every
other documented-but-unverified method is removed in turn to check that the
opening reports it and never gifts settlements away. Passing here is not
engine verification.
"""
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from build_mvp_v027 import SCRIPT_PATH, build_script_v027

HOST = '3k_main_faction_gao_gan'
DONG = '3k_main_faction_dong_zhuo'
YUAN = '3k_main_faction_yuan_shao'
LU_BU = '3k_main_template_historical_lu_bu_hero_fire'
GAO = '3k_main_template_historical_gao_shun_hero_fire'
DIAO = '3k_main_template_historical_lady_diao_chan_hero_water'
OFFICER = '3k_main_template_test_gao_gan_officer'
BUNDLE = '3k_dlc04_effect_bundle_free_force'
REGION = '3k_main_region_taiyuan'
TAG = '[FGLL 190 V027]'
GAO_GAN_FORCE = 50
OFFICER_FORCE = 51


def lua_list(table):
    return [table[i] for i in range(1, len(table) + 1)]


def stage(logs, name):
    """(ok, result) of the single STAGE line for name; fails if absent or repeated."""
    found = re.findall(r'STAGE ' + re.escape(name) + r' ok=(true|false) result=(.*)', logs)
    assert len(found) == 1, (name, found)
    return found[0][0] == 'true', found[0][1]


class V027Base(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.mock = self.lua.execute(
            (ROOT / 'tests/mock_mvp_v024_campaign.lua').read_text())
        options = self.mock['options']
        options['use_clock'] = True
        options['max_retinues_per_force'] = 3
        # V0.2.6 runtime: CAPABILITY modify_character.default_force_orientation_angle=nil
        self.mock['drop_method']('modify_character', 'default_force_orientation_angle')
        # V0.2.5/V0.2.6 runtime: Lu Bu starts in Dong Zhuo's faction leading an army.
        lu_bu = self.mock['get_character'](LU_BU)
        lu_bu['faction'] = DONG
        self.mock['add_force'](DONG, 70, 5, lu_bu['cqi'])
        # V0.2.6 runtime: preflight lieutenant:wrong_faction (assumed Dong Zhuo's court).
        self.mock['get_character'](GAO)['faction'] = DONG
        # V0.2.6 runtime: Gao Gan treasury=3000 regions=1 forces=2, at war with Dong Zhuo.
        self.mock['regions']['3k_main_region_shangdang']['owner'] = YUAN
        self.mock['forces'][GAO_GAN_FORCE]['units'] = 6
        officer = self.mock['add_character'](
            self.lua.table_from({'template': OFFICER, 'faction': HOST}))
        self.mock['add_force'](HOST, OFFICER_FORCE, 5, officer)
        self.mock['factions'][HOST]['treasury'] = 3000
        self.mock['war_pairs'][HOST + '|' + DONG] = True
        self.config = self.lua.execute(
            (ROOT / 'src/campaigns/flying_general/config_v027.lua').read_text())
        self.script = build_script_v027().decode('utf-8')
        self.runner = self.lua.eval(
            'function(source, env) local f = assert(loadstring(source)); '
            'setfenv(f, env); f() end')

    def run_everything(self, script=None):
        self.runner(script or self.script, self.mock['env'])
        self.mock['run_first_tick_callbacks']()
        self.mock['fire_turn_start'](HOST, 1)
        self.mock['run_all_callbacks']()
        return '\n'.join(str(x) for x in lua_list(self.mock['logs']))

    def calls(self, key):
        return [dict(c) for c in lua_list(self.mock[key])]

    def assert_settlement_kept(self, logs):
        self.assertEqual(self.calls('region_transfer_calls'), [])
        self.assertEqual(self.mock['region_owner'](REGION), HOST)
        ok, result = stage(logs, 'landless')
        self.assertFalse(ok)
        self.assertIn('gate_blocked:', result)
        self.assertIn('settlements_kept=1', result)

    def assert_no_army_created(self):
        self.assertEqual(self.calls('force_calls'), [])
        self.assertEqual(self.calls('create_calls'), [])


class V027BuildTests(V027Base):
    def test_script_compiles_and_contains_no_army_creation(self):
        LuaRuntime(unpack_returned_tuples=True).compile(self.script)
        self.assertEqual(SCRIPT_PATH, 'script/campaign/mod/zzzz_fgll_190_v027.lua')
        self.assertIn("'add_existing_character_as_retinue'", self.script)
        self.assertIn("'apply_automatic_deal_between_factions'", self.script)
        for absent in (':create_force(', 'create_force_with_existing_general(',
                       'create_force_with_general(', 'default_force_orientation_angle(',
                       'spawn_character_create_army(', 'kill_character',
                       'owning_military_force'):
            self.assertNotIn(absent, self.script)
        # The shared MVP adapter (packaged for session/snapshot reads) can create
        # characters; the V0.2.7 opening itself never does.
        for relative in ('src/bootstrap_v027_opening.lua',
                         'src/adapters/three_kingdoms_opening_v027.lua'):
            source = (ROOT / relative).read_text(encoding='utf-8')
            self.assertNotIn('create_character', source)
            self.assertNotIn('fgll_mvp_adapter.create', source)
        # Shared V0.2.x bootstrap, mercenary and Momentum stay out of the pack.
        for absent in ('fgll_190_retain_companion', 'fgll_190_bootstrap_turn_start',
                       'fgll_mercenary_adapter', 'fgll_momentum_adapter', 'enable_diplomacy'):
            self.assertNotIn(absent, self.script)

    def test_config_is_versioned_and_defers_unproven_work(self):
        mvp = self.config['mvp']
        self.assertEqual(mvp['opening']['state_group'], 'fgll_v027_opening')
        templates = [c['template'] for c in lua_list(mvp['characters'])]
        self.assertEqual(templates, [LU_BU, GAO])
        self.assertNotIn(DIAO, templates)
        for spec in lua_list(mvp['characters']):
            self.assertFalse(spec['allow_create'])
        self.assertEqual(mvp['opening']['max_retinues_per_force'], 3)
        for key in ('diaochan', 'army_creation', 'mercenary_bootstrap'):
            self.assertTrue(mvp['deferred'][key])


class V027OpeningTests(V027Base):
    def test_mock_reproduces_v026_runtime_failure(self):
        # Guard on the mock itself: unchanged V0.2.6 must fail exactly as in the game.
        from build_mvp_v026 import build_script_v026
        logs = self.run_everything(build_script_v026().decode('utf-8'))
        self.assertIn('STEP establish_lu_bu_leadership ok=true result=moved:leader_ready', logs)
        self.assertIn("BLOCKER host_prepare army_failed:default_force_orientation_angle:"
                      "attempt to call method 'default_force_orientation_angle' (a nil value)",
                      logs)
        self.assertEqual(self.mock['vassal_of'][HOST], YUAN)

    def test_realistic_start_completes_all_stages(self):
        logs = self.run_everything()
        self.assertNotIn('BLOCKER', logs)
        self.assertIn(TAG + ' FIRST_TICK armed turn=1 singleplayer', logs)
        self.assertIn('START_STATE vassal_master=' + YUAN + ' at_war_with_enemy=true', logs)

        ok, result = stage(logs, 'independence')
        self.assertTrue(ok)
        self.assertIn('deal_applied;master_before=' + YUAN + ';precheck=true;returned=true;'
                      'master_after=nil;is_vassal_after=false;war_with_former_master=false;'
                      'war_with_enemy=true', result)
        self.assertEqual(self.calls('deal_calls'), [{
            'primary': HOST, 'target': YUAN, 'silent': True,
            'deal': 'data_defined_situation_vassal_declares_independence'}])
        precheck = self.calls('diplomacy_precheck_calls')
        self.assertEqual(precheck[0]['params'], 'faction_key:' + YUAN)
        self.assertEqual(stage(logs, 'war_with_enemy'), (True, 'already_at_war'))
        self.assertEqual(self.calls('war_calls'), [])

        ok, result = stage(logs, 'anchor_army')
        self.assertTrue(ok)
        self.assertEqual(result, 'force_cqi=50;general=3k_main_template_historical_gao_gan_hero_metal'
                                 ';units=6;retinues=1')
        self.assertEqual(len(re.findall(r'ARMY force_cqi=', logs)), 2)

        self.assertEqual(stage(logs, 'lu_bu_leader'), (True, 'moved:leader_ready'))
        ok, result = stage(logs, 'lu_bu_join_army')
        self.assertTrue(ok)
        self.assertIn('force_cqi=50;in_character_list=true;in_retinues=true', result)
        ok, _ = stage(logs, 'gao_shun_join_army')
        self.assertTrue(ok)
        lu_bu = self.mock['get_character'](LU_BU)
        self.assertEqual(lu_bu['faction'], HOST)
        self.assertEqual(lu_bu['retinue_force'], GAO_GAN_FORCE)
        self.assertEqual(self.mock['factions'][HOST]['leader_cqi'], lu_bu['cqi'])
        self.assertEqual(self.mock['get_character'](GAO)['retinue_force'], GAO_GAN_FORCE)
        attach = self.calls('attach_calls')
        self.assertEqual([c['template'] for c in attach], [LU_BU, GAO])
        self.assertTrue(all(c['force'] == GAO_GAN_FORCE and c['flag'] is True for c in attach))

        self.assertEqual(stage(logs, 'funds'), (True, 'treasury_ready:before=3000;after=8000'))
        self.assertEqual(stage(logs, 'landless'), (True, 'regions_transferred:1;regions_now=0'))
        self.assertEqual(self.mock['region_owner'](REGION), YUAN)
        self.assertIsNotNone(self.mock['factions'][HOST]['bundles'][BUNDLE])
        self.assertIn('END opening independence=true war_with_enemy=true anchor_army=50 '
                      'lu_bu_leader=true lu_bu_in_army=true gao_shun_in_army=true funds=true '
                      'landless=done regions=0', logs)
        self.assert_no_army_created()

        # Order: independence before any character change; army joined before the gift.
        events = [str(e) for e in lua_list(self.mock['events'])]
        self.assertLess(events.index('break_vassalage:' + YUAN), events.index('move:' + LU_BU))
        self.assertLess(events.index('attach:' + LU_BU), events.index('transfer:' + REGION))
        self.assertTrue(self.mock['has_saved']('fgll_v027_opening', 'complete'))

    def test_missing_retinue_method_reports_and_keeps_settlement(self):
        self.mock['drop_method']('modify_force', 'add_existing_character_as_retinue')
        logs = self.run_everything()
        self.assertNotIn('BLOCKER', logs)
        self.assertEqual(stage(logs, 'lu_bu_join_army_request'), (
            False, 'method_missing:modify_military_force.add_existing_character_as_retinue'))
        self.assertEqual(stage(logs, 'lu_bu_join_army'), (False, 'request_failed'))
        self.assertEqual(stage(logs, 'gao_shun_join_army'),
                         (False, 'skipped:lu_bu_request_failed'))
        self.assertEqual(self.calls('attach_calls'), [])
        # Independence and leadership are unaffected by the army failure.
        self.assertTrue(stage(logs, 'independence')[0])
        self.assertIsNone(self.mock['vassal_of'][HOST])
        self.assertEqual(stage(logs, 'lu_bu_leader'), (True, 'moved:leader_ready'))
        # Gao Shun is not moved when Lu Bu could not join.
        self.assertEqual(self.mock['template_faction'](GAO), DONG)
        self.assert_settlement_kept(logs)
        self.assertIn('lu_bu_not_in_anchor_army', stage(logs, 'landless')[1])
        self.assertNotIn('independence_not_confirmed', stage(logs, 'landless')[1])
        self.assertIn('END opening independence=true', logs)
        self.assert_no_army_created()

    def test_missing_modify_military_force_accessor_reports_and_keeps_settlement(self):
        self.mock['drop_method']('modify_model', 'get_modify_military_force')
        logs = self.run_everything()
        self.assertEqual(stage(logs, 'lu_bu_join_army_request'), (
            False, 'method_missing:modify_model.get_modify_military_force'))
        self.assertIn('modify_model.get_modify_military_force=nil', logs)
        self.assertEqual(self.calls('attach_calls'), [])
        self.assert_settlement_kept(logs)

    def test_missing_optional_faction_queries_fall_back_to_manager_readback(self):
        self.mock['drop_method']('faction', 'is_vassal')
        self.mock['drop_method']('faction', 'can_apply_automatic_diplomatic_deal')
        logs = self.run_everything()
        self.assertIn('faction.can_apply_automatic_diplomatic_deal=nil faction.is_vassal=nil', logs)
        ok, result = stage(logs, 'independence')
        self.assertTrue(ok)
        self.assertIn('precheck=unavailable', result)
        self.assertIn('is_vassal_after=unavailable', result)
        self.assertEqual(len(self.calls('deal_calls')), 1)
        self.assertEqual(stage(logs, 'landless')[0], True)

    def test_precheck_rejection_makes_no_deal_and_keeps_settlement(self):
        self.mock['options']['can_apply_result'] = False
        logs = self.run_everything()
        ok, result = stage(logs, 'independence')
        self.assertFalse(ok)
        self.assertTrue(result.startswith('precheck_rejected;master_before=' + YUAN
                                          + ';precheck=false;returned=not_called;'), result)
        self.assertIn('master_after=' + YUAN, result)
        self.assertEqual(self.calls('deal_calls'), [])
        self.assertEqual(self.mock['vassal_of'][HOST], YUAN)
        # Later stages still ran and are reported on their own.
        self.assertTrue(stage(logs, 'lu_bu_join_army')[0])
        self.assert_settlement_kept(logs)
        self.assertIn('independence_not_confirmed', stage(logs, 'landless')[1])

    def test_deal_reported_applied_without_effect_is_not_confirmed(self):
        self.mock['options']['break_ignores_effect'] = True
        logs = self.run_everything()
        ok, result = stage(logs, 'independence')
        self.assertFalse(ok)
        self.assertIn('deal_applied;not_confirmed;', result)
        self.assertIn('returned=true;master_after=' + YUAN + ';is_vassal_after=true', result)
        self.assert_settlement_kept(logs)

    def test_missing_manager_method_is_reported_without_other_damage(self):
        self.mock['drop_method']('diplomacy', 'apply_automatic_deal_between_factions')
        logs = self.run_everything()
        self.assertIn('diplomacy_manager.apply_automatic_deal_between_factions=nil', logs)
        ok, result = stage(logs, 'independence')
        self.assertFalse(ok)
        self.assertTrue(result.startswith(
            'method_missing:diplomacy_manager.apply_automatic_deal_between_factions;'), result)
        self.assertTrue(stage(logs, 'lu_bu_join_army')[0])
        self.assert_settlement_kept(logs)

    def test_war_with_former_master_blocks_the_gift(self):
        self.mock['options']['independence_causes_war'] = True
        logs = self.run_everything()
        ok, result = stage(logs, 'independence')
        self.assertTrue(ok)
        self.assertIn('war_with_former_master=true', result)
        self.assert_settlement_kept(logs)
        self.assertIn('recipient_at_war_with_host:true', stage(logs, 'landless')[1])
        self.assertEqual(self.mock['factions'][HOST]['bundles'][BUNDLE], None)

    def test_full_army_is_skipped_for_one_with_free_retinue_slots(self):
        for template in ('3k_test_retinue_a', '3k_test_retinue_b'):
            cqi = self.mock['add_character'](
                self.lua.table_from({'template': template, 'faction': HOST}))
            self.mock['get_character'](template)['retinue_force'] = GAO_GAN_FORCE
            self.mock['forces'][GAO_GAN_FORCE]['members'][cqi] = True
        logs = self.run_everything()
        self.assertIn('ARMY force_cqi=50 general=3k_main_template_historical_gao_gan_hero_metal '
                      'units=6 retinues=3 armed_citizenry=false eligible=false', logs)
        ok, result = stage(logs, 'anchor_army')
        self.assertTrue(ok)
        self.assertTrue(result.startswith('force_cqi=51;'), result)
        self.assertEqual(self.mock['get_character'](LU_BU)['retinue_force'], OFFICER_FORCE)
        self.assertTrue(stage(logs, 'landless')[0])

    def test_no_eligible_army_skips_join_and_keeps_settlement(self):
        self.mock['forces'][GAO_GAN_FORCE]['units'] = 2
        self.mock['forces'][OFFICER_FORCE]['units'] = 1
        logs = self.run_everything()
        self.assertEqual(stage(logs, 'anchor_army'), (False, 'no_eligible_army'))
        self.assertEqual(stage(logs, 'lu_bu_join_army'), (False, 'skipped:no_anchor_army'))
        self.assertEqual(self.calls('attach_calls'), [])
        self.assertTrue(stage(logs, 'independence')[0])
        self.assertTrue(stage(logs, 'lu_bu_leader')[0])
        self.assert_settlement_kept(logs)
        self.assertIn('no_anchor_army', stage(logs, 'landless')[1])

    def test_silent_join_noop_is_caught_by_readback(self):
        self.mock['options']['retinue_attach_noop'] = True
        logs = self.run_everything()
        self.assertTrue(stage(logs, 'lu_bu_join_army_request')[0])
        self.assertIn('POLL join attempt=8/8 lu_bu=false', logs)
        ok, result = stage(logs, 'lu_bu_join_army')
        self.assertFalse(ok)
        self.assertIn('force_cqi=nil;in_character_list=false;in_retinues=false', result)
        self.assertIn('after_polls=8', result)
        self.assertEqual(len(self.calls('attach_calls')), 2)
        self.assert_settlement_kept(logs)

    def test_retinue_seen_only_through_force_lists_still_counts(self):
        self.mock['options']['retinue_hidden_from_character_force'] = True
        logs = self.run_everything()
        ok, result = stage(logs, 'lu_bu_join_army')
        self.assertTrue(ok)
        self.assertIn('has_force=false;force_cqi=nil;in_character_list=true;in_retinues=true',
                      result)
        self.assertTrue(stage(logs, 'landless')[0])

    def test_duplicate_lu_bu_blocks_character_stages_only(self):
        self.mock['add_character'](self.lua.table_from({'template': LU_BU, 'faction': HOST}))
        logs = self.run_everything()
        self.assertIn('PREFLIGHT role=leader action=block reason=duplicate_character', logs)
        self.assertEqual(stage(logs, 'lu_bu_leader'),
                         (False, 'preflight_block:duplicate_character'))
        self.assertEqual(self.calls('move_calls'), [])
        self.assertTrue(stage(logs, 'independence')[0])
        self.assert_settlement_kept(logs)

    def test_reload_never_repeats_the_opening(self):
        self.run_everything()
        deals = len(self.calls('deal_calls'))
        moves = len(self.calls('move_calls'))
        before = len(lua_list(self.mock['logs']))
        logs = self.run_everything()
        new_lines = [str(x) for x in lua_list(self.mock['logs'])][before:]
        self.assertIn(TAG + ' SKIP opening already_attempted', new_lines)
        self.assertEqual(len(self.calls('deal_calls')), deals)
        self.assertEqual(len(self.calls('move_calls')), moves)

    def test_attempt_marker_precedes_first_mutation(self):
        self.mock['drop_method']('modify_force', 'add_existing_character_as_retinue')
        self.run_everything()
        self.assertTrue(self.mock['has_saved']('fgll_v027_opening', 'attempted'))
        self.assertTrue(self.mock['has_saved']('fgll_v027_opening', 'complete'))

    def test_turn_two_trace_reports_vassalage_and_land(self):
        self.run_everything()
        before = len(lua_list(self.mock['logs']))
        self.mock['fire_turn_start'](HOST, 2)
        lines = [str(x) for x in lua_list(self.mock['logs'])][before:]
        self.assertEqual(lines, [TAG + ' TREASURY turn=2 treasury=8000 regions=0 forces=2 '
                                 'regionless_bundle=true vassal_master=nil'])

    def test_patron_lines_are_read_only_evidence(self):
        self.mock['add_faction']('3k_main_faction_cao_cao', self.lua.table_from({'treasury': 4000}))
        logs = self.run_everything()
        patrons = re.findall(r'PATRON (.*)', logs)
        self.assertEqual(len(patrons), 4)
        self.assertIn('faction=' + YUAN + ' alive=true human=false at_war=false '
                      'vassal_master=nil has_access=false access_precheck=false', patrons)
        self.assertIn('faction=3k_main_faction_cao_cao alive=true human=false at_war=false '
                      'vassal_master=nil has_access=false access_precheck=false', patrons)
        self.assertIn('faction=3k_main_faction_liu_bei alive=false', patrons)
        # Only the independence deal is ever applied; patrons are only queried.
        self.assertEqual(len(self.calls('deal_calls')), 1)
        prechecks = [c['deal'] for c in self.calls('diplomacy_precheck_calls')]
        self.assertEqual(prechecks.count('data_defined_situation_military_access'), 2)

    def test_capabilities_record_runtime_nil_orientation_without_calling_it(self):
        logs = self.run_everything()
        self.assertIn('modify_character.default_force_orientation_angle=nil', logs)
        self.assertIn('modify_military_force.add_existing_character_as_retinue=function', logs)
        self.assert_no_army_created()


class FindCallShapesV027Tests(unittest.TestCase):
    def test_reports_new_calls_and_manager_definitions(self):
        with tempfile.TemporaryDirectory() as tmp:
            scripts = pathlib.Path(tmp) / 'audit' / 'x' / 'extracted' / 'script'
            scripts.mkdir(parents=True)
            (scripts / 'manager.lua').write_text(
                'function diplomacy_manager:apply_automatic_deal_between_factions(a, b, deal, silent)\n'
                '    local fa = cm:query_faction(a)\n'
                '    if not fa:can_apply_automatic_diplomatic_deal(deal, cm:query_faction(b), "faction_key:" .. b) then\n'
                '        return false\n'
                '    end\n'
                '    local ignored_body_line = 1\n'
                '    cm:modify_faction(a):apply_automatic_diplomatic_deal(deal, cm:query_faction(b), "faction_key:" .. b)\n'
                '    return true\n'
                'end\n'
                'local mf = cm:modify_model():get_modify_military_force(force)\n'
                'mf:add_existing_character_as_retinue(cm:modify_character(c), true)\n',
                encoding='utf-8')
            result = subprocess.run(
                [sys.executable, str(ROOT / 'tools/find_call_shapes.py'), '--root', tmp],
                capture_output=True, text=True, check=True)
        out = result.stdout
        self.assertIn('### def apply_automatic_deal_between_factions', out)
        self.assertIn('audit/x/extracted/script/manager.lua:3: if not fa:can_apply_automatic', out)
        self.assertIn('manager.lua:7: cm:modify_faction(a):apply_automatic_diplomatic_deal', out)
        self.assertNotIn('ignored_body_line', out)
        self.assertIn('## get_modify_military_force (1 shown', out)
        self.assertIn('## add_existing_character_as_retinue (1 shown', out)
        self.assertIn('## can_apply_automatic_diplomatic_deal (1 shown', out)
        self.assertNotIn(tmp, out)


if __name__ == '__main__':
    unittest.main(verbosity=2)
