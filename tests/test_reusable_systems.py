"""Focused pure-rule tests; no campaign bootstrap or engine initialization required."""
import pathlib
import unittest

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODULES = {
    'territory': 'src/systems/territory_policy.lua',
    'contracts': 'src/systems/mercenary_contracts.lua',
    'patronage': 'src/systems/patronage.lua',
    'recruitment': 'src/systems/recruitment.lua',
    'recovery': 'src/systems/recovery.lua',
    'momentum': 'src/systems/momentum.lua',
    'narrative': 'src/systems/narrative_events.lua',
}


def lua_table(lua, value):
    if isinstance(value, dict):
        table = lua.table()
        for key, item in value.items():
            table[key] = lua_table(lua, item)
        return table
    if isinstance(value, (list, tuple)):
        table = lua.table()
        for index, item in enumerate(value, 1):
            table[index] = lua_table(lua, item)
        return table
    return value


def lua_list(table):
    return [table[index] for index in range(1, len(table) + 1)]


class ReusableSystemsTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.modules = {name: self.lua.execute((ROOT / path).read_text(encoding='utf-8'))
                        for name, path in MODULES.items()}

    def test_all_modules_compile_and_are_engine_independent(self):
        forbidden = ('cm:', 'core:add_listener', 'query_model()', '3k_main_faction_', '3k_dlc')
        for name, relative in MODULES.items():
            source = (ROOT / relative).read_text(encoding='utf-8')
            with self.subTest(module=name):
                self.assertFalse(any(token in source for token in forbidden))
                self.assertIsNotNone(self.modules[name])

    def test_territory_eligibility_uses_current_region_owners_and_diplomacy(self):
        module = self.modules['territory']
        spec = lua_table(self.lua, {'patron': 'patron-a', 'region_keys': ['one', 'two']})
        snapshot = lua_table(self.lua, {
            'patron_alive': True, 'at_war': False,
            'region_owners': {'one': 'patron-a', 'two': 'other'},
        })
        result = module.evaluate(spec, snapshot)
        self.assertTrue(result['eligible'])
        self.assertEqual(lua_list(result['regions']), ['one'])

    def test_territory_blocks_war_unknown_ownership_and_duplicates(self):
        module = self.modules['territory']
        spec = lua_table(self.lua, {'patron': 'p', 'region_keys': ['r']})
        snapshot = lua_table(self.lua, {'patron_alive': True, 'at_war': True,
                                        'region_owners': {'r': 'p'}})
        self.assertIn('at_war_with_patron', lua_list(module.evaluate(spec, snapshot)['blockers']))
        snapshot['at_war'] = False
        snapshot['region_owners'] = None
        self.assertIn('region_ownership_unknown', lua_list(module.evaluate(spec, snapshot)['blockers']))
        dup = lua_table(self.lua, {'patron': 'p', 'region_keys': ['r', 'r']})
        snapshot['region_owners'] = lua_table(self.lua, {'r': 'p'})
        self.assertIn('region_key_duplicate:r', lua_list(module.evaluate(dup, snapshot)['blockers']))

    def test_contract_accept_is_affordable_and_emits_stable_deposit_intent(self):
        module = self.modules['contracts']
        spec = lua_table(self.lua, {'id': 'job-1', 'mercenary': 'merc-a',
                                    'objective': {'kind': 'battles', 'target': 2},
                                    'duration': 5, 'deposit': 10, 'reward': 30})
        result = module.plan_accept(spec, lua_table(self.lua, {}), lua_table(self.lua,
                                                                              {'turn': 4, 'treasury': 50}))
        self.assertTrue(result['ready'])
        self.assertEqual(result['action'], 'accept')
        self.assertEqual(result['state']['active']['deadline_turn'], 9)
        self.assertEqual(result['intents'][1]['id'], 'job-1:deposit')
        self.assertEqual(result['intents'][1]['amount'], 10)

    def test_contract_rejects_active_or_unaffordable_offer(self):
        module = self.modules['contracts']
        spec = lua_table(self.lua, {'id': 'job-2', 'mercenary': 'merc-a',
                                    'objective': {'kind': 'battles', 'target': 1},
                                    'duration': 2, 'deposit': 7, 'reward': 5})
        active_state = lua_table(self.lua, {'active': {'id': 'other'}})
        result = module.plan_accept(spec, active_state, lua_table(self.lua, {'turn': 1, 'treasury': 99}))
        self.assertIn('contract_already_active', lua_list(result['blockers']))
        result = module.plan_accept(spec, lua_table(self.lua, {}), lua_table(self.lua,
                                                                              {'turn': 1, 'treasury': 6}))
        self.assertIn('deposit_unaffordable', lua_list(result['blockers']))

    def test_contract_progress_completes_and_expiry_is_terminal(self):
        module = self.modules['contracts']
        contract = lua_table(self.lua, {'id': 'c', 'mercenary': 'm',
                                        'objective': {'kind': 'battles', 'target': 2},
                                        'progress': 1, 'accepted_turn': 1, 'deadline_turn': 3,
                                        'deposit': 4, 'reward': 10, 'status': 'active'})
        completed = module.plan_progress(contract, 2, 3)
        self.assertEqual(completed['action'], 'complete')
        self.assertEqual(completed['contract']['status'], 'completed')
        expired = module.plan_progress(contract, 2, 4)
        self.assertEqual(expired['action'], 'expire')
        self.assertEqual(expired['contract']['status'], 'expired')

    def test_contract_settlement_deduplicates_reward(self):
        module = self.modules['contracts']
        contract = lua_table(self.lua, {'id': 'c', 'status': 'completed', 'reward': 8, 'deposit': 3})
        settled = lua_table(self.lua, [])
        first = module.plan_settlement(contract, settled, 'success', 'settle:c:1')
        self.assertEqual(first['intents'][1]['kind'], 'pay_reward')
        again = module.plan_settlement(contract, first['next_settled'], 'success', 'settle:c:1')
        self.assertEqual(again['action'], 'duplicate_noop')
        self.assertEqual(len(again['intents']), 0)

    def test_patronage_accepts_one_living_peaceful_patron(self):
        module = self.modules['patronage']
        spec = lua_table(self.lua, {'patron': 'p', 'duration': 4})
        snapshot = lua_table(self.lua, {'patron_alive': True, 'at_war': False})
        result = module.plan_accept(spec, lua_table(self.lua, {}), snapshot, 7)
        self.assertEqual(result['state']['active']['expires_turn'], 11)
        duplicate = module.plan_accept(spec, result['state'], snapshot, 7)
        self.assertIn('patronage_already_active', lua_list(duplicate['blockers']))

    def test_patronage_reconciles_war_death_and_expiry_without_region_assumptions(self):
        module = self.modules['patronage']
        state = lua_table(self.lua, {'active': {'patron': 'p', 'accepted_turn': 1, 'expires_turn': 5}})
        war = module.plan_reconcile(state, lua_table(self.lua, {'patron_alive': True, 'at_war': True}), 2)
        self.assertEqual(war['state']['last_ended']['reason'], 'war_with_patron')
        alive = module.plan_reconcile(state, lua_table(self.lua, {'patron_alive': True, 'at_war': False}), 5)
        self.assertEqual(alive['action'], 'retain')
        expired = module.plan_reconcile(state, lua_table(self.lua, {'patron_alive': True, 'at_war': False}), 6)
        self.assertEqual(expired['state']['last_ended']['reason'], 'patronage_expired')

    def test_recruitment_plans_only_configured_affordable_unit_when_eligible(self):
        module = self.modules['recruitment']
        spec = lua_table(self.lua, {'roster': [{'key': 'unit-a', 'cost': 20}]})
        eligibility = lua_table(self.lua, {'eligible': True})
        request = lua_table(self.lua, {'unit': 'unit-a'})
        result = module.plan(spec, eligibility, request, lua_table(self.lua, {'treasury': 25}))
        self.assertEqual(result['action'], 'recruit')
        self.assertEqual(result['intents'][1]['cost'], 20)
        poor = module.plan(spec, eligibility, request, lua_table(self.lua, {'treasury': 19}))
        self.assertIn('unit_unaffordable', lua_list(poor['blockers']))
        denied = module.plan(spec, lua_table(self.lua, {'eligible': False}), request,
                             lua_table(self.lua, {'treasury': 25}))
        self.assertIn('territory_not_eligible', lua_list(denied['blockers']))

    def test_recruitment_capability_is_explicit_and_never_assumed(self):
        module = self.modules['recruitment']
        spec = lua_table(self.lua, {'roster': [{'key': 'unit-a', 'cost': 1,
                                               'requires_capability': 'access_mode_x'}]})
        args = (spec, lua_table(self.lua, {'eligible': True}),
                lua_table(self.lua, {'unit': 'unit-a'}),
                lua_table(self.lua, {'treasury': 10, 'capabilities': {'access_mode_x': False}}))
        result = module.plan(*args)
        self.assertIn('recruitment_capability_unavailable:access_mode_x', lua_list(result['blockers']))

    def test_recovery_applies_and_removes_only_configured_owned_effects(self):
        module = self.modules['recovery']
        spec = lua_table(self.lua, {'benefits': [{'key': 'fgll_replenish'}, {'key': 'fgll_supplies'}]})
        eligible = module.plan(spec, lua_table(self.lua, {'eligible': True}),
                               lua_table(self.lua, {'owned_effects': {'fgll_replenish': True}}))
        self.assertEqual(lua_list(eligible['apply']), ['fgll_supplies'])
        lost = module.plan(spec, lua_table(self.lua, {'eligible': False}),
                           lua_table(self.lua, {'owned_effects': {
                               'fgll_replenish': True, 'foreign_effect': True}}))
        self.assertEqual(lua_list(lost['remove']), ['fgll_replenish'])
        self.assertNotIn('foreign_effect', lua_list(lost['remove']))

    def test_recovery_blocks_unknown_effect_state_and_noops_when_already_reconciled(self):
        module = self.modules['recovery']
        spec = lua_table(self.lua, {'benefits': [{'key': 'benefit'}]})
        missing = module.plan(spec, lua_table(self.lua, {'eligible': True}), lua_table(self.lua, {}))
        self.assertIn('owned_effect_state_unknown', lua_list(missing['blockers']))
        same = module.plan(spec, lua_table(self.lua, {'eligible': True}),
                           lua_table(self.lua, {'owned_effects': {'benefit': True}}))
        self.assertEqual(same['action'], 'none')

    def test_momentum_is_bounded_deduplicated_and_reports_single_band_change(self):
        module = self.modules['momentum']
        spec = lua_table(self.lua, {'minimum': 0, 'maximum': 10,
                                    'thresholds': [{'at': 3, 'key': 'surge'}, {'at': 7, 'key': 'legend'}]})
        state = lua_table(self.lua, {'value': 2, 'applied_events': [], 'last_change_turn': 1})
        changed = module.plan_change(spec, state, 8, 'battle:42', 2)
        self.assertEqual(changed['state']['value'], 10)
        self.assertEqual(changed['old_band'], None)
        self.assertEqual(changed['new_band'], 'legend')
        duplicate = module.plan_change(spec, changed['state'], 2, 'battle:42', 3)
        self.assertEqual(duplicate['action'], 'duplicate_noop')
        self.assertEqual(duplicate['state']['value'], 10)

    def test_momentum_inactivity_decays_once_per_stable_turn_identity(self):
        module = self.modules['momentum']
        spec = lua_table(self.lua, {'minimum': 0, 'maximum': 10, 'thresholds': [],
                                    'inactivity_after': 3, 'inactivity_loss': 2})
        state = lua_table(self.lua, {'value': 5, 'applied_events': [], 'last_change_turn': 2})
        decay = module.plan_inactivity(spec, state, 5)
        self.assertEqual(decay['state']['value'], 3)
        retry = module.plan_inactivity(spec, decay['state'], 5)
        self.assertEqual(retry['action'], 'none')
        self.assertEqual(retry['state']['value'], 3)
        later = module.plan_inactivity(spec, decay['state'], 8)
        self.assertEqual(later['state']['value'], 1)
        early = module.plan_inactivity(spec, state, 4)
        self.assertEqual(early['action'], 'none')

    def test_narrative_conditions_filter_choices_and_emit_consequences_as_intents(self):
        module = self.modules['narrative']
        event = lua_table(self.lua, {
            'id': 'event.placeholder', 'dialogue_key': 'fgll_event_placeholder_title',
            'condition': {'fact': 'chapter', 'op': 'eq', 'value': 1},
            'choices': [
                {'id': 'accept', 'label_key': 'fgll_choice_accept',
                 'condition': {'fact': 'momentum', 'op': 'gte', 'value': 3},
                 'consequences': [{'kind': 'add_momentum', 'amount': 1, 'event_id': 'choice:accept'}]},
                {'id': 'decline', 'label_key': 'fgll_choice_decline', 'consequences': []},
            ],
        })
        facts = lua_table(self.lua, {'chapter': 1, 'momentum': 4})
        available = module.available(event, facts)
        self.assertEqual(available['action'], 'show')
        self.assertEqual([available['choices'][i]['id'] for i in range(1, len(available['choices']) + 1)],
                         ['accept', 'decline'])
        restricted = module.available(event, lua_table(self.lua, {'chapter': 1, 'momentum': 1}))
        self.assertEqual(len(restricted['choices']), 1)
        self.assertEqual(restricted['choices'][1]['id'], 'decline')
        chosen = module.plan_choice(event, 'accept', facts)
        self.assertEqual(chosen['intents'][1]['kind'], 'add_momentum')
        self.assertEqual(chosen['intents'][1]['event_id'], 'choice:accept')

    def test_narrative_invalid_consequence_and_unknown_choice_fail_closed(self):
        module = self.modules['narrative']
        event = lua_table(self.lua, {'id': 'e', 'dialogue_key': 'dlg',
                                    'choices': [{'id': 'choice', 'label_key': 'label',
                                                 'consequences': [{'kind': 'unknown'}]}]})
        invalid = module.validate(event)
        self.assertFalse(invalid['valid'])
        event['choices'][1]['consequences'] = lua_table(self.lua, [])
        unavailable = module.available(event, lua_table(self.lua, {'ready': False}))
        self.assertEqual(unavailable['action'], 'show')
        blocked = module.plan_choice(event, 'missing', lua_table(self.lua, {'ready': False}))
        self.assertIn('choice_not_available', lua_list(blocked['blockers']))


if __name__ == '__main__':
    unittest.main(verbosity=2)
