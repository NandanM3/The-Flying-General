"""V0.2.8 sword for hire: opening compromise, employment loop, economy, Diaochan.

Mocked engine only (tests/mock_mvp_v024_campaign.lua). setUp reproduces the
V0.2.5-V0.2.7 runtime start (Lu Bu commanding a Dong Zhuo army, Gao Gan with
one region, treasury 3000, vassal of Yuan Shao, at war with Dong Zhuo, the
nil orientation method) plus the V0.2.7 user report that independence caused
war with Yuan Shao. Passing here is not engine verification: dilemma,
incident, bundle and economy calls are documentation-level until the gaming
PC confirms them.
"""
import pathlib
import re
import sys
import unittest

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from build_mvp_v028 import SCRIPT_PATH, build_script_v028

HOST = '3k_main_faction_gao_gan'
DONG = '3k_main_faction_dong_zhuo'
YUAN = '3k_main_faction_yuan_shao'
CAO = '3k_main_faction_cao_cao'
LIU = '3k_main_faction_liu_bei'
SUN = '3k_main_faction_sun_jian'
LU_BU = '3k_main_template_historical_lu_bu_hero_fire'
GAO = '3k_main_template_historical_gao_shun_hero_fire'
DIAO = '3k_main_template_historical_lady_diao_chan_hero_water'
DONG_INCIDENT = '3k_main_historical_dong_chain_plot_npc_01_incident'
TAG = '[FGLL 190 V028] '


def lua_list(table):
    return [table[i] for i in range(1, len(table) + 1)]


class EmploymentRules(unittest.TestCase):
    """Pure systems/employment.lua and systems/story_beats.lua."""

    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.E = self.lua.execute((ROOT / 'src/systems/employment.lua').read_text())
        config = self.lua.execute((ROOT / 'src/campaigns/flying_general/config_v028.lua').read_text())
        self.cfg = config['mvp']['employment']
        self.peace = self.facts()

    def facts(self, **override):
        base = {}
        for key in (CAO, LIU, SUN, YUAN):
            fact = {'valid': True, 'alive': True, 'human': False, 'at_war': key == YUAN}
            fact.update(override.get(key, {}))
            base[key] = self.lua.table_from(fact)
        return self.lua.table_from(base)

    def accept(self, state, employer, turn):
        prompt = self.lua.table_from({'action': 'offer', 'employer': employer, 'rival': False, 'cursor': 1})
        state = self.E['mark_prompt'](state, prompt, turn)
        result = self.E['apply_choice'](self.cfg, state, 'offer', employer, 'FIRST', turn)
        self.assertIsNone(result['blocker'])
        return result['state'], lua_list(result['events'])

    def test_config_is_valid(self):
        self.assertEqual(lua_list(self.E['validate_config'](self.cfg)), [])

    def test_codec_round_trip_and_rejections(self):
        state, _ = self.accept(self.E['open_board'](self.E['new_state']())[0], CAO, 3)
        state['declined'][LIU] = 9
        raw = self.E['encode'](state)
        again = self.E['decode'](raw)
        self.assertEqual(self.E['encode'](again), raw)
        for bad in ('', 'v=2;st=unemployed', 'v=1;st=employed;seq=0;bo=1;cur=0;lot=0;lrt=0;dc=;rb=;sp=0,0,-1,0',
                    raw.replace('st=employed', 'st=weird'), raw + ';v=1'):
            decoded, err = self.E['decode'](bad)
            self.assertIsNone(decoded, bad)
            self.assertTrue(err)

    def test_stipend_paid_once_per_turn_from_next_turn(self):
        state, events = self.accept(self.E['open_board'](self.E['new_state']())[0], CAO, 3)
        self.assertEqual(events[0]['kind'], 'contract_started')
        same = self.E['plan_turn'](self.cfg, state, self.peace, 3)
        self.assertEqual(len(same['intents']), 0, 'no payment on the acceptance turn')
        first = self.E['plan_turn'](self.cfg, state, self.peace, 4)
        intents = lua_list(first['intents'])
        self.assertEqual([(i['kind'], i['amount'], i['id']) for i in intents], [('stipend', 1500, 'c1:t4')])
        self.assertTrue(intents[0]['first_of_contract'])
        repeat = self.E['plan_turn'](self.cfg, first['state'], self.peace, 4)
        self.assertEqual(len(repeat['intents']), 0, 'same turn twice pays once')
        nxt = self.E['plan_turn'](self.cfg, repeat['state'], self.peace, 5)
        self.assertFalse(lua_list(nxt['intents'])[0]['first_of_contract'])

    def test_support_is_bounded_and_ends_at_first_contract(self):
        state = self.E['new_state']()
        paid = []
        for turn in range(1, 12):
            plan = self.E['plan_turn'](self.cfg, state, self.peace, turn)
            state = plan['state']
            paid += [(turn, i['amount']) for i in lua_list(plan['intents'])]
        self.assertEqual(paid, [(t, 700) for t in range(2, 7)])
        self.assertTrue(state['support']['ended'])
        self.assertEqual(state['support']['ended_reason'], 'max_turns')
        early = self.E['plan_turn'](self.cfg, self.E['new_state'](), self.peace, 2)['state']
        employed, _ = self.accept(self.E['open_board'](early)[0], CAO, 2)
        self.assertEqual(employed['support']['ended_reason'], 'employed')
        after = self.E['plan_turn'](self.cfg, employed, self.peace, 3)
        self.assertEqual([i['kind'] for i in lua_list(after['intents'])], ['stipend'])

    def test_eligibility_reasons(self):
        state = self.E['open_board'](self.E['new_state']())[0]
        state['declined'][SUN] = 10
        facts = self.facts(**{LIU: {'alive': False}})
        eligible, reasons = self.E['eligibility'](self.cfg, state, facts, 5)
        self.assertEqual(lua_list(eligible), [CAO])
        self.assertEqual(reasons[LIU], 'dead')
        self.assertEqual(reasons[SUN], 'declined_recently')
        self.assertEqual(reasons[YUAN], 'at_war')
        broken = self.lua.table_from({CAO: self.lua.table_from({'error': 'x'})})
        _, reasons = self.E['eligibility'](self.cfg, state, broken, 5)
        self.assertEqual(reasons[CAO], 'query_error')
        self.assertEqual(reasons[LIU], 'no_facts')

    def test_offer_rotation_decline_and_rival_switch(self):
        state = self.E['open_board'](self.E['new_state']())[0]
        prompt = self.E['plan_prompt'](self.cfg, state, self.peace, 1)
        self.assertEqual(prompt['reason'], 'before_first_offer_turn')
        prompt = self.E['plan_prompt'](self.cfg, state, self.peace, 2)
        self.assertEqual((prompt['action'], prompt['employer']), ('offer', CAO))
        state = self.E['mark_prompt'](state, prompt, 2)
        self.assertEqual(self.E['plan_prompt'](self.cfg, state, self.peace, 2)['reason'], 'pending:offer')
        declined = self.E['apply_choice'](self.cfg, state, 'offer', CAO, 'SECOND', 2)
        state = declined['state']
        self.assertEqual(state['declined'][CAO], 5)
        prompt = self.E['plan_prompt'](self.cfg, state, self.peace, 3)
        self.assertEqual(prompt['employer'], LIU)
        state = self.E['mark_prompt'](state, prompt, 3)
        state = self.E['apply_choice'](self.cfg, state, 'offer', LIU, 'FIRST', 3)['state']
        # Rival bid after rival_interval turns; accepting switches employer.
        self.assertEqual(self.E['plan_prompt'](self.cfg, state, self.peace, 6)['reason'], 'employed')
        rival = self.E['plan_prompt'](self.cfg, state, self.peace, 7)
        self.assertEqual((rival['action'], rival['rival'], rival['employer']), ('offer', True, SUN))
        state = self.E['mark_prompt'](state, rival, 7)
        switched = self.E['apply_choice'](self.cfg, state, 'offer', SUN, 'FIRST', 7)
        kinds = [(e['kind'], e['employer'], e['reason']) for e in lua_list(switched['events'])]
        self.assertEqual(kinds, [('contract_ended', LIU, 'switched'), ('contract_started', SUN, None)])
        self.assertEqual(switched['state']['rehire_block'][LIU], 15)
        self.assertEqual(switched['state']['contract']['id'], 'c2')

    def test_review_ends_or_keeps_service(self):
        state, _ = self.accept(self.E['open_board'](self.E['new_state']())[0], CAO, 2)
        review = self.E['plan_prompt'](self.cfg, state, self.peace, 7)
        self.assertEqual((review['action'], review['employer']), ('review', CAO))
        marked = self.E['mark_prompt'](state, review, 7)
        kept = self.E['apply_choice'](self.cfg, marked, 'review', CAO, 'SECOND', 7)
        self.assertEqual(kept['state']['contract']['next_review_turn'], 12)
        ended = self.E['apply_choice'](self.cfg, marked, 'review', CAO, 'FIRST', 7)
        self.assertIsNone(ended['state']['contract'])
        self.assertEqual(ended['state']['ended']['reason'], 'ended_by_player')
        self.assertEqual(len(self.E['plan_turn'](self.cfg, ended['state'], self.peace, 8)['intents']), 0)
        _, reasons = self.E['eligibility'](self.cfg, ended['state'], self.peace, 14)
        self.assertEqual(reasons[CAO], 'rehire_cooldown')
        eligible, _ = self.E['eligibility'](self.cfg, ended['state'], self.peace, 15)
        self.assertIn(CAO, lua_list(eligible))

    def test_choice_guards(self):
        state = self.E['open_board'](self.E['new_state']())[0]
        self.assertEqual(self.E['apply_choice'](self.cfg, state, 'offer', CAO, 'FIRST', 2)['blocker'], 'no_pending_prompt')
        prompt = self.E['plan_prompt'](self.cfg, state, self.peace, 2)
        state = self.E['mark_prompt'](state, prompt, 2)
        self.assertTrue(self.E['apply_choice'](self.cfg, state, 'offer', LIU, 'FIRST', 2)['blocker'].startswith('prompt_mismatch'))
        self.assertEqual(self.E['apply_choice'](self.cfg, state, 'offer', CAO, 'THIRD', 2)['blocker'], 'choice_unknown')

    def test_employer_war_death_and_unknown_facts(self):
        state, _ = self.accept(self.E['open_board'](self.E['new_state']())[0], CAO, 2)
        war = self.E['plan_turn'](self.cfg, state, self.facts(**{CAO: {'at_war': True}}), 3)
        self.assertEqual(lua_list(war['events'])[0]['reason'], 'war_with_employer')
        self.assertEqual(len(war['intents']), 0)
        dead = self.E['plan_turn'](self.cfg, state, self.facts(**{CAO: {'alive': False}}), 3)
        self.assertEqual(lua_list(dead['events'])[0]['reason'], 'employer_dead')
        unknown = self.E['plan_turn'](self.cfg, state, self.lua.table_from({CAO: self.lua.table_from({'error': 'x'})}), 3)
        self.assertEqual(len(unknown['intents']), 0)
        self.assertEqual(len(unknown['events']), 0)
        self.assertIn('employer_unknown:no_payment', lua_list(unknown['notes']))

    def test_pending_prompt_expires(self):
        state = self.E['open_board'](self.E['new_state']())[0]
        state = self.E['mark_prompt'](state, self.E['plan_prompt'](self.cfg, state, self.peace, 2), 2)
        self.assertIsNotNone(self.E['plan_turn'](self.cfg, state, self.peace, 3)['state']['pending'])
        plan = self.E['plan_turn'](self.cfg, state, self.peace, 4)
        self.assertIsNone(plan['state']['pending'])
        self.assertTrue(lua_list(plan['notes'])[0].startswith('pending_expired'))

    def test_story_beats_once_and_never_pay(self):
        beats = self.lua.execute((ROOT / 'src/systems/story_beats.lua').read_text())
        config = self.lua.execute((ROOT / 'src/campaigns/flying_general/config_v028.lua').read_text())
        records = config['mvp']['records']
        state = beats['new_state']()
        event = self.lua.table_from({'kind': 'contract_started', 'employer': CAO})
        beat = beats['beat'](records, 'cao_cao', state, event, self.lua.table_from({'diaochan_present': False}))
        self.assertEqual(beat['key'], 'fgll_v028_story_red_hare_cao_cao_g')
        state = beats['mark'](state, beat['flag'])
        self.assertIsNone(beats['beat'](records, 'liu_bei', state, event, None))
        silver = self.lua.table_from({'kind': 'stipend_paid', 'contract': 'c1', 'first_of_contract': True})
        self.assertEqual(beats['beat'](records, None, state, silver, None)['flag'], 'silver_c1')
        auto = self.lua.table_from({'kind': 'contract_ended', 'reason': 'war_with_employer'})
        self.assertEqual(beats['beat'](records, None, state, auto, None)['key'], records['story']['contract_ended'])
        manual = self.lua.table_from({'kind': 'contract_ended', 'reason': 'ended_by_player'})
        self.assertIsNone(beats['beat'](records, None, state, manual, None))
        raw = beats['encode'](state)
        self.assertEqual(beats['encode'](beats['decode'](raw)), raw)
        self.assertIsNone(beats['decode']('v9:x')[0])
        source = (ROOT / 'src/systems/story_beats.lua').read_text()
        self.assertNotIn('treasury', source)
        self.assertNotIn('env', source)


class V028Base(unittest.TestCase):
    packed = True

    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.mock = self.lua.execute((ROOT / 'tests/mock_mvp_v024_campaign.lua').read_text())
        options = self.mock['options']
        options['use_clock'] = True
        options['max_retinues_per_force'] = 3
        options['independence_causes_war'] = True  # V0.2.7 user report
        self.mock['drop_method']('modify_character', 'default_force_orientation_angle')
        lu_bu = self.mock['get_character'](LU_BU)
        lu_bu['faction'] = DONG
        self.mock['add_force'](DONG, 70, 5, lu_bu['cqi'])
        self.mock['get_character'](GAO)['faction'] = DONG
        self.mock['regions']['3k_main_region_shangdang']['owner'] = YUAN
        self.mock['forces'][50]['units'] = 6
        self.mock['factions'][HOST]['treasury'] = 3000
        self.mock['war_pairs'][HOST + '|' + DONG] = True
        for key in (CAO, LIU, SUN):
            self.mock['add_faction'](key, self.lua.table_from({'human': False, 'treasury': 5000}))
        self.runner = self.lua.eval(
            'function(source, env) local f = assert(loadstring(source)); setfenv(f, env); f() end')

    def load_script(self):
        self.runner(build_script_v028(self.packed, 'test').decode('utf-8'), self.mock['env'])
        self.mock['run_first_tick_callbacks']()

    def turn(self, turn, treasury_delta=0):
        self.mock['state']['turn'] = turn
        if treasury_delta:
            self.mock['factions'][HOST]['treasury'] += treasury_delta
        self.mock['fire_turn_start'](HOST, turn)
        self.mock['run_all_callbacks']()

    def start(self):
        self.load_script()
        self.turn(1)

    def logs(self):
        return [line[len(TAG):] for line in lua_list(self.mock['logs']) if line.startswith(TAG)]

    def lines(self, prefix):
        return [line for line in self.logs() if line.startswith(prefix)]

    def stage(self, name):
        found = [re.match(r'STAGE ' + re.escape(name) + r' ok=(true|false) result=(.*)', line)
                 for line in self.logs()]
        found = [m for m in found if m]
        self.assertEqual(len(found), 1, (name, self.logs()))
        return found[0].group(1) == 'true', found[0].group(2)

    def triggers(self, kind=None):
        calls = [(c['kind'], c['key']) for c in lua_list(self.mock['trigger_calls'])]
        return [c for c in calls if kind is None or c[0] == kind]

    def choose(self, key, index, crosscheck=None):
        self.mock['fire_dilemma_choice'](key, index, HOST, crosscheck)
        self.mock['run_all_callbacks']()

    def treasury(self):
        return self.mock['factions'][HOST]['treasury']


class V028Opening(V028Base):
    def test_build_has_versioned_path_and_compiles(self):
        self.assertEqual(SCRIPT_PATH, 'script/campaign/mod/zzzz_fgll_190_v028.lua')
        script = build_script_v028(True, 'x').decode('utf-8')
        ok = self.lua.eval('function(s) return loadstring(s) ~= nil end')(script)
        self.assertTrue(ok)
        self.assertIn('local fgll_records = {packed = true', script)
        for source in ('bootstrap_v028_opening.lua', 'bootstrap_v028_turns.lua',
                       'adapters/three_kingdoms_employment_v028.lua'):
            text = (ROOT / 'src' / source).read_text()
            self.assertNotIn('transfer_regions_to_recipient', text)
            self.assertNotIn('settlement_gifted', text)
            self.assertNotIn('kill_character', text)
            self.assertNotIn('decrease_treasury', text)

    def test_opening_keeps_settlement_and_leaves_lu_bu_deployment_to_player(self):
        self.start()
        self.assertEqual(self.stage('independence')[0], True)
        self.assertEqual(self.stage('lu_bu_leader')[0], True)
        self.assertEqual(self.stage('lu_bu_deploy'), (True, 'manual_by_player'))
        self.assertEqual(self.stage('gao_shun_move'), (True, 'moved'))
        self.assertTrue(self.stage('gao_shun_join_army')[0])
        self.assertEqual(self.stage('funds'), (True, 'treasury_ready:before=3000;after=8000'))
        self.assertEqual(len(self.mock['region_transfer_calls']), 0)
        self.assertEqual(self.mock['region_owner']('3k_main_region_taiyuan'), HOST)
        attached = [c['template'] for c in lua_list(self.mock['attach_calls'])]
        self.assertEqual(attached, [GAO], 'Lu Bu is never auto-joined')
        end = self.lines('END opening')[0]
        self.assertIn('lu_bu_deploy=manual', end)
        self.assertIn('regions=1', end)
        self.assertFalse(any(b['bundle'] == '3k_dlc04_effect_bundle_free_force'
                             for b in lua_list(self.mock['bundle_calls'])))

    def test_diaochan_created_once_when_never_created(self):
        self.start()
        ok, detail = self.stage('diaochan')
        self.assertTrue(ok)
        self.assertTrue(detail.startswith('create:created;verified_cqi='))
        self.assertEqual(self.mock['count_template'](DIAO), 1)
        self.assertEqual(self.mock['template_faction'](DIAO), HOST)
        self.assertEqual([c['subtype'] for c in lua_list(self.mock['create_calls'])], ['3k_general_water'])
        self.assertIn(('incident', 'fgll_v028_story_letter'), self.triggers())
        # Next turns never create again or re-fire the letter.
        self.turn(2)
        self.turn(3)
        self.assertEqual(len(self.mock['create_calls']), 1)
        self.assertEqual(self.triggers('incident').count(('incident', 'fgll_v028_story_letter')), 1)

    def test_diaochan_moved_from_another_court(self):
        self.mock['add_character'](self.lua.table_from({'template': DIAO, 'faction': DONG}))
        self.start()
        ok, detail = self.stage('diaochan')
        self.assertTrue(ok, detail)
        self.assertTrue(detail.startswith('move_from:' + DONG))
        self.assertEqual(len(self.mock['create_calls']), 0)
        self.assertEqual(self.mock['template_faction'](DIAO), HOST)

    def test_diaochan_dead_is_not_resurrected(self):
        self.mock['add_character'](self.lua.table_from({'template': DIAO, 'faction': DONG, 'dead': True}))
        self.start()
        self.assertEqual(self.stage('diaochan'), (False, 'blocked:template_dead'))
        self.assertEqual(len(self.mock['create_calls']), 0)
        self.assertNotIn(('incident', 'fgll_v028_story_letter'), self.triggers())
        self.assertTrue(self.stage('funds')[0], 'other stages continue')

    def test_diaochan_duplicates_block(self):
        self.mock['add_character'](self.lua.table_from({'template': DIAO, 'faction': DONG}))
        self.mock['add_character'](self.lua.table_from({'template': DIAO, 'faction': YUAN}))
        self.start()
        self.assertEqual(self.stage('diaochan'), (False, 'blocked:duplicate_character;matches=2'))
        self.assertEqual(len(self.mock['create_calls']), 0)
        self.assertEqual(len([m for m in lua_list(self.mock['move_calls']) if m['template'] == DIAO]), 0)

    def test_diaochan_retained_after_dong_zhuo_incident_only(self):
        self.start()
        # 190E MTU moves her to Dong Zhuo when the chain-plot incident fires.
        character = self.mock['get_character'](DIAO)
        character['faction'] = DONG
        self.mock['fire_incident'](DONG_INCIDENT)
        self.mock['run_all_callbacks']()
        self.assertEqual(self.mock['template_faction'](DIAO), HOST)
        self.assertTrue(any(line.startswith('DIAOCHAN returned from=' + DONG + ' ok=true') for line in self.logs()))
        # Anywhere else she is reported, not moved.
        character['faction'] = YUAN
        self.turn(2)
        self.assertEqual(self.mock['template_faction'](DIAO), YUAN)
        self.assertTrue(any(line.startswith('DIAOCHAN elsewhere faction=' + YUAN) for line in self.logs()))

    def test_still_vassal_keeps_board_closed(self):
        self.mock['options']['allow_break'] = False
        self.start()
        self.turn(2)
        self.assertTrue(any(line.startswith('BOARD closed vassal_master=' + YUAN) for line in self.logs()))
        self.assertEqual(self.triggers('dilemma'), [])
        self.assertNotIn(('incident', 'fgll_v028_story_spear'), self.triggers())


class V028Employment(V028Base):
    def test_full_loop_offer_accept_pay_review_end(self):
        self.start()
        self.assertEqual(self.triggers('incident')[:2], [('incident', 'fgll_v028_story_letter'),
                                                          ('incident', 'fgll_v028_story_spear')])
        self.turn(2, treasury_delta=-1300)
        self.assertIn(('dilemma', 'fgll_v028_offer_cao_cao'), self.triggers())
        self.assertEqual(self.treasury(), 8000 - 1300 + 700)
        economy = self.lines('ECONOMY turn=2')[0]
        self.assertIn('game_net=-1300:since_turn_1', economy)
        self.assertIn('paid_support=700', economy)
        self.choose('fgll_v028_offer_cao_cao', 0)
        self.assertTrue(any(l.startswith('CONTRACT started employer=' + CAO + ' id=c1') for l in self.logs()))
        self.assertIn(('incident', 'fgll_v028_story_red_hare_cao_cao_d'), self.triggers())
        self.assertIn('fgll_v028_status_serving_cao_cao', self.mock['factions'][HOST]['bundles'])
        self.assertNotIn('fgll_v028_status_unemployed', self.mock['factions'][HOST]['bundles'])
        before = self.treasury()
        self.turn(3)
        self.assertEqual(self.treasury(), before + 1500)
        self.assertIn(('incident', 'fgll_v028_story_silver'), self.triggers())
        for t in range(4, 8):
            self.turn(t)
        self.assertEqual(self.triggers('incident').count(('incident', 'fgll_v028_story_silver')), 1)
        # Turn 6: rival bid; decline it. Turn 7: review is due once the bid is answered.
        self.assertIn(('dilemma', 'fgll_v028_offer_liu_bei'), self.triggers())
        self.choose('fgll_v028_offer_liu_bei', 1)
        self.turn(8)
        self.assertIn(('dilemma', 'fgll_v028_oath'), self.triggers())
        self.choose('fgll_v028_oath', 0)
        self.assertTrue(any(l.startswith('CONTRACT ended employer=' + CAO) and 'reason=ended_by_player' in l
                            for l in self.logs()))
        self.assertIn('fgll_v028_status_unemployed', self.mock['factions'][HOST]['bundles'])
        after_end = self.treasury()
        self.turn(9)
        self.assertEqual(self.treasury(), after_end, 'no stipend and no support after the service ended')
        pay_ids = [re.search(r' id=(\S+)', l).group(1) for l in self.lines('PAY ')]
        self.assertEqual(len(pay_ids), len(set(pay_ids)), 'every payment id is unique')

    def test_reload_same_turn_never_pays_twice(self):
        self.start()
        self.turn(2)
        self.choose('fgll_v028_offer_cao_cao', 0)
        self.turn(3)
        paid = self.treasury()
        # Simulated load of a save taken after the turn-3 payment: the script is
        # executed again, its first tick settles anything due, then the turn-start
        # event fires again for the same turn.
        self.load_script()
        self.mock['run_all_callbacks']()
        self.mock['fire_turn_start'](HOST, 3)
        self.mock['run_all_callbacks']()
        self.assertEqual(self.treasury(), paid)
        self.assertEqual(len([l for l in self.lines('PAY kind=stipend') if 'id=c1:t3' in l]), 1)
        # A save from before the payment (ledger not yet advanced) pays exactly once on load.
        group = self.mock['saved']['fgll_v028_employment']
        group['state'] = group['state'].replace('c1,' + CAO + ',1500,2,3,1,7', 'c1,' + CAO + ',1500,2,2,0,7')
        self.mock['factions'][HOST]['treasury'] = paid - 1500
        self.load_script()
        self.mock['run_all_callbacks']()
        self.assertEqual(self.treasury(), paid)
        self.assertEqual(len([l for l in self.lines('PAY kind=stipend') if 'id=c1:t3' in l]), 2)

    def test_state_written_before_payment_and_failed_payment_not_retried(self):
        self.start()
        self.turn(2)
        self.choose('fgll_v028_offer_cao_cao', 0)
        self.mock['drop_method']('modify_faction', 'increase_treasury')
        self.turn(3)
        line = [l for l in self.lines('PAY kind=stipend')][0]
        self.assertIn('ok=false', line)
        self.assertIn('method_missing:modify_faction.increase_treasury', line)
        self.load_script()
        self.mock['run_all_callbacks']()
        self.assertEqual(len(self.lines('PAY kind=stipend')), 1, 'no automatic retry')

    def test_records_not_packed_shows_nothing_but_logs_and_support(self):
        self.packed = False
        self.start()
        self.turn(2)
        self.assertEqual(self.triggers(), [])
        self.assertTrue(any('detail=would_offer:records_not_packed' in l for l in self.lines('PROMPT kind=offer')))
        self.assertTrue(any(l.startswith('STORY would_fire key=fgll_v028_story_spear') for l in self.logs()))
        self.assertEqual(self.treasury(), 8700)
        self.assertEqual(len(self.mock['bundle_calls']), 0)

    def test_missing_trigger_method_clears_the_prompt(self):
        self.mock['drop_method']('modify_faction', 'trigger_dilemma')
        self.start()
        self.turn(2)
        line = self.lines('PROMPT kind=offer')[0]
        self.assertIn('launched=false detail=method_missing:modify_faction.trigger_dilemma', line)
        self.assertIn('pending=none', self.lines('STATUS turn=2')[0])
        self.turn(3)
        self.assertEqual(len(self.lines('PROMPT kind=offer')), 2, 'offered again next turn')

    def test_stale_crosscheck_never_overrides_the_index(self):
        # Base scripts: choice() is 0-based and authoritative; dilemma_choice_made may
        # still hold an earlier answer to the same offer key (e.g. a past decline).
        self.start()
        self.turn(2)
        self.choose('fgll_v028_offer_cao_cao', 0, crosscheck=1)
        self.assertTrue(any(l.startswith('NOTE choice_crosscheck_differs') for l in self.logs()))
        self.assertTrue(any(l.startswith('CONTRACT started employer=' + CAO) for l in self.logs()))
        self.choose('fgll_v028_offer_liu_bei', 0)  # no such prompt pending
        self.assertTrue(any(l.startswith('BLOCKER choice no_pending_prompt') for l in self.logs()))
        self.assertFalse(any(l.startswith('CONTRACT started employer=' + LIU) for l in self.logs()))

    def test_crosscheck_used_when_index_unmapped(self):
        self.start()
        self.turn(2)
        self.choose('fgll_v028_offer_cao_cao', 7, crosscheck=0)
        self.assertTrue(any(l.startswith('CONTRACT started employer=' + CAO) for l in self.logs()))

    def test_unmapped_index_without_crosscheck_does_nothing(self):
        self.start()
        self.turn(2)
        self.choose('fgll_v028_offer_cao_cao', 7)
        self.assertTrue(any(l.startswith('BLOCKER choice_unmapped') for l in self.logs()))
        self.assertFalse(any(l.startswith('CONTRACT started') for l in self.logs()))

    def test_war_with_employer_ends_contract_with_notice(self):
        self.start()
        self.turn(2)
        self.choose('fgll_v028_offer_cao_cao', 0)
        self.turn(3)
        self.mock['war_pairs'][HOST + '|' + CAO] = True
        before = self.treasury()
        self.turn(4)
        self.assertTrue(any('reason=war_with_employer' in l for l in self.lines('CONTRACT ended')))
        self.assertIn(('incident', 'fgll_v028_notice_contract_ended'), self.triggers())
        self.assertEqual(self.treasury(), before)
        self.assertIn('fgll_v028_status_unemployed', self.mock['factions'][HOST]['bundles'])

    def test_corrupt_state_blocks_payments_and_prompts(self):
        self.start()
        self.mock['saved']['fgll_v028_employment']['state'] = 'v=9;st=employed'
        before = self.treasury()
        self.turn(2)
        self.assertTrue(any(l.startswith('BLOCKER employment_state state_version:9') for l in self.logs()))
        self.assertEqual(self.treasury(), before)
        self.assertEqual(self.triggers('dilemma'), [])

    def test_status_bundle_sync_touches_only_own_keys(self):
        self.mock['factions'][HOST]['bundles']['3k_dlc04_effect_bundle_free_force'] = -1
        self.start()
        self.turn(2)
        self.choose('fgll_v028_offer_cao_cao', 0)
        bundles = self.mock['factions'][HOST]['bundles']
        self.assertIn('3k_dlc04_effect_bundle_free_force', bundles)
        removed = [c['bundle'] for c in lua_list(self.mock['bundle_calls']) if c['action'] == 'remove']
        self.assertEqual(removed, ['fgll_v028_status_unemployed'])

    def test_court_and_economy_lines_are_read_only(self):
        self.start()
        court = self.lines('COURT turn=1')
        self.assertTrue(any('template=' + LU_BU in l and 'protected=true' in l for l in court))
        self.assertTrue(any('template=3k_main_template_historical_gao_minister_test' in l and 'protected=false' in l
                            for l in court))
        self.assertIn('projected_net_income=', self.lines('ECONOMY turn=1')[0])
        self.mock['drop_method']('faction', 'projected_net_income')
        self.mock['drop_method']('force', 'upkeep')
        self.turn(2)
        economy = self.lines('ECONOMY turn=2')[0]
        self.assertIn('projected_net_income=unavailable', economy)
        self.assertIn('force_upkeep=unavailable', economy)


if __name__ == '__main__':
    unittest.main()
