"""V0.2.8 Rage of Lu Bu override guard (tools/ability_override.py): +5000 damage and morale damage.

Synthetic packs only: ability keys, phases, stats and numbers are invented
for the test. Table versions match the gaming-PC report
(docs/diagnostics/2026-12-19-v028-evidence/db_versions.txt). Passing proves
the guard refuses unsafe or unverified changes and touches exactly what the
spec names; it does not identify the real ability, which is pending
evidence from 'python tools/inspect_local_db.py ability'.
"""
import pathlib
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from build_mvp import encode_db
from build_probe import pack_bytes
from game_data import GameData, Pack
from inspect_db import decode, schemas
import ability_override as A

SCHEMA = schemas(ROOT / 'references/schema_subset_3k.ron')
VERSIONS = {'unit_abilities_tables': 18, 'unit_special_abilities_tables': 49,
            'special_ability_to_special_ability_phase_junctions_tables': 1,
            'special_ability_phases_tables': 32, 'special_ability_phase_stat_effects_tables': 3,
            'battle_vortexs_tables': 15, 'land_units_to_unit_abilites_junctions_tables': 0,
            'effect_bonus_value_unit_ability_junctions_tables': 0}
STATS = 'special_ability_phase_stat_effects_tables'
SCOPE = ['effect:test_skill_rage', 'land_unit:test_lu_bu_unit']


def row(table, **values):
    defaults = {'StringU8': '', 'StringU16': '', 'Boolean': False, 'I16': 0, 'I32': 0, 'I64': 0,
                'F32': 0.0, 'F64': 0.0, 'OptionalStringU8': None, 'OptionalStringU16': None}
    out = {name: defaults[kind] for name, kind in SCHEMA[table][VERSIONS[table]]}
    assert not set(values) - set(out), set(values) - set(out)
    out.update(values)
    return out


def tables(shared=False, rage_allies=False):
    t = {
        'unit_abilities_tables': [row('unit_abilities_tables', key=k) for k in ('test_rage', 'test_other', 'test_fear')],
        'unit_special_abilities_tables': [
            row('unit_special_abilities_tables', key='test_rage', vortex='test_vortex', splash_attack_damage=5000,
                recharge_time=60.0, active_time=10.0),
            row('unit_special_abilities_tables', key='test_other'),
            row('unit_special_abilities_tables', key='test_fear')],
        'special_ability_to_special_ability_phase_junctions_tables': [
            row('special_ability_to_special_ability_phase_junctions_tables', special_ability='test_rage',
                phase='test_rage_phase', order=1),
            row('special_ability_to_special_ability_phase_junctions_tables', special_ability='test_fear',
                phase='test_fear_phase', order=1)],
        'special_ability_phases_tables': [
            row('special_ability_phases_tables', id='test_rage_phase', duration=10.0, damage_amount=40,
                affects_enemies=True, affects_allies=rage_allies),
            row('special_ability_phases_tables', id='test_fear_phase', affects_enemies=True)],
        STATS: [
            row(STATS, phase='test_rage_phase', stat='test_melee_damage_stat', value=20.0, how='add'),
            row(STATS, phase='test_fear_phase', stat='test_stat_morale', value=-8.0, how='add'),
            row(STATS, phase='test_fear_phase', stat='test_speed', value=-5.0, how='add')],
        'battle_vortexs_tables': [row('battle_vortexs_tables', vortex_key='test_vortex', damage=100, damage_ap=30,
                                      duration=6.0, goal_radius=15.0)],
        'land_units_to_unit_abilites_junctions_tables': [
            row('land_units_to_unit_abilites_junctions_tables', ability='test_rage', land_unit='test_lu_bu_unit')],
        'effect_bonus_value_unit_ability_junctions_tables': [
            row('effect_bonus_value_unit_ability_junctions_tables', effect='test_skill_rage', bonus_value_id='enable',
                unit_ability='test_rage')],
    }
    if shared:
        t['special_ability_to_special_ability_phase_junctions_tables'].append(
            row('special_ability_to_special_ability_phase_junctions_tables', special_ability='test_other',
                phase='test_rage_phase', order=1))
        t['unit_special_abilities_tables'][1]['vortex'] = 'test_vortex'
    return t


def damage(**override):
    base = dict(enabled=True, table='unit_special_abilities_tables', match={'key': 'test_rage'},
                field='splash_attack_damage', expected_before=5000, op='add', value=5000)
    base.update(override)
    return base


def morale(**override):
    base = dict(enabled=True, phase='test_rage_phase',
                precedent={'phase': 'test_fear_phase', 'stat': 'test_stat_morale'}, value=-10)
    base.update(override)
    return base


def spec(damage_spec=None, morale_spec=None, **override):
    base = dict(enabled=True, ability_key='test_rage', damage=damage_spec or dict(enabled=False),
                morale=morale_spec or dict(enabled=False), accept_scope=list(SCOPE), evidence='synthetic test')
    base.update(override)
    return base


class AbilityOverride(unittest.TestCase):
    def data(self, t):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        files = {f'db/{name}/data__': encode_db(name, VERSIONS[name], rows, 'test-guid', True, SCHEMA)
                 for name, rows in t.items()}
        path = pathlib.Path(tmp.name) / 'test_base.pack'
        path.write_bytes(pack_bytes(files))
        return GameData([Pack(path.name, path, False)], SCHEMA)

    def run_override(self, s, t=None):
        return A.build_ability_override(self.data(t or tables()), s)

    def assertRefused(self, prefix, result):
        self.assertEqual(result['status'], 'refused', result)
        self.assertEqual(result['files'], {})
        self.assertTrue(result['detail'].startswith(prefix), result['detail'])

    def decoded(self, result, table):
        return decode(result['files'][f'db/{table}/@fgll_v028_rage'], SCHEMA[table], exact=True)['rows']

    def test_committed_spec_matches_user_approved_buff_and_scope(self):
        committed = A.load_spec()
        self.assertTrue(committed['enabled'])
        self.assertEqual((committed['damage']['op'], committed['damage']['value']), ('add', 5000))
        self.assertTrue(committed['morale']['enabled'])
        self.assertEqual(committed['morale']['value'], -25)
        self.assertEqual(committed['ability_key'], '3k_main_ability_rage_of_lu_bu')
        self.assertEqual(committed['damage']['expected_before'], 2500)
        self.assertEqual(sorted(committed['accept_scope']), [
            'effect:3k_dlc06_effect_attribute_cannot_dismount',
            'effect:3k_main_skill_ability_recharge',
            'effect:3k_main_skill_rage_of_lu_bu',
            'land_unit:3k_main_hero_fire_lu_bu',
        ])

    def test_plus_5000_damage_changes_only_that_field(self):
        result = self.run_override(spec(damage()))
        self.assertEqual(result['status'], 'packed', result)
        self.assertEqual(result['detail'], 'packed:damage:splash_attack_damage:5000->10000')
        (changed,) = self.decoded(result, 'unit_special_abilities_tables')
        original = tables()['unit_special_abilities_tables'][0]
        self.assertEqual(changed['splash_attack_damage'], 10000)
        self.assertEqual({k: v for k, v in changed.items() if k != 'splash_attack_damage'},
                         {k: v for k, v in original.items() if k != 'splash_attack_damage'})
        self.assertEqual(result['report']['scope'], SCOPE)

    def test_phase_and_vortex_damage_and_multiply(self):
        phase = self.run_override(spec(damage(table='special_ability_phases_tables', match={'id': 'test_rage_phase'},
                                              field='damage_amount', expected_before=40)))
        self.assertEqual(phase['detail'], 'packed:damage:damage_amount:40->5040')
        vortex = self.run_override(spec(damage(table='battle_vortexs_tables', match={'vortex_key': 'test_vortex'},
                                               field='damage', expected_before=100, op='multiply', value=1.25)))
        self.assertEqual(vortex['detail'], 'packed:damage:damage:100->125')

    def test_morale_row_copies_installed_morale_stat(self):
        result = self.run_override(spec(damage(), morale()))
        self.assertEqual(result['status'], 'packed', result)
        self.assertEqual(result['detail'],
                         'packed:damage:splash_attack_damage:5000->10000;morale:test_stat_morale:-10.0')
        self.assertEqual(self.decoded(result, STATS), [
            dict(phase='test_rage_phase', stat='test_stat_morale', value=-10.0, how='add')])
        self.assertEqual(len(result['files']), 2)

    def test_morale_guards(self):
        self.assertRefused('morale_sign_differs_from_precedent', self.run_override(spec(morale_spec=morale(value=10))))
        self.assertRefused('precedent_not_morale_stat', self.run_override(spec(morale_spec=morale(
            precedent={'phase': 'test_fear_phase', 'stat': 'test_speed'}, value=-10))))
        self.assertRefused('morale_phase_not_enemy_only', self.run_override(
            spec(morale_spec=morale()), tables(rage_allies=True)))
        self.assertRefused('morale_phase_not_linked_to_ability', self.run_override(spec(morale_spec=morale(
            phase='test_fear_phase'))))
        t = tables()
        t[STATS].append(row(STATS, phase='test_rage_phase', stat='test_stat_morale', value=-1.0, how='add'))
        self.assertRefused('morale_stat_already_on_phase', self.run_override(spec(morale_spec=morale()), t))
        self.assertRefused('row_not_found', self.run_override(spec(morale_spec=morale(
            precedent={'phase': 'test_fear_phase', 'stat': 'test_missing_stat'}))))

    def test_scope_must_be_accepted_exactly(self):
        self.assertRefused('scope_not_accepted', self.run_override(spec(damage(), accept_scope=[])))
        shared = spec(morale_spec=morale())
        self.assertRefused('scope_not_accepted', self.run_override(shared, tables(shared=True)))
        accepted = spec(morale_spec=morale(), accept_scope=SCOPE + ['ability:test_other'])
        self.assertEqual(self.run_override(accepted, tables(shared=True))['status'], 'packed')
        vortex = spec(damage(table='battle_vortexs_tables', match={'vortex_key': 'test_vortex'}, field='damage',
                             expected_before=100))
        self.assertRefused('scope_not_accepted', self.run_override(vortex, tables(shared=True)))

    def test_preview_reports_plan_and_scope_without_packing(self):
        draft = spec(damage(), morale(), enabled=False, accept_scope=[])
        self.assertEqual(self.run_override(draft)['status'], 'disabled')
        result = A.build_ability_override(self.data(tables()), draft, preview=True)
        self.assertEqual(result['status'], 'preview', result)
        self.assertEqual(result['files'], {})
        self.assertEqual(result['detail'], 'preview:damage:splash_attack_damage:5000->10000;morale:test_stat_morale:-10.0')
        self.assertEqual(result['report']['scope'], SCOPE)
        self.assertFalse(result['report']['scope_accepted'])
        self.assertTrue(A.build_ability_override(self.data(tables()), spec(damage()), preview=True)
                        ['report']['scope_accepted'])
        self.assertRefused('before_value_mismatch', A.build_ability_override(
            self.data(tables()), spec(damage(expected_before=1), enabled=False), preview=True))

    def test_cooldown_duration_radius_fields_refused(self):
        for table, field, match in (('special_ability_phases_tables', 'duration', {'id': 'test_rage_phase'}),
                                    ('special_ability_phases_tables', 'ability_recharge_change',
                                     {'id': 'test_rage_phase'}),
                                    ('battle_vortexs_tables', 'goal_radius', {'vortex_key': 'test_vortex'}),
                                    ('unit_special_abilities_tables', 'recharge_time', {'key': 'test_rage'})):
            self.assertRefused('not_a_damage_field', self.run_override(spec(damage(table=table, field=field,
                                                                                   match=match))))

    def test_non_damage_stat_refused(self):
        t = tables()
        t[STATS].append(row(STATS, phase='test_rage_phase', stat='test_speed', value=5.0, how='add'))
        result = self.run_override(spec(damage(table=STATS, match={'phase': 'test_rage_phase', 'stat': 'test_speed'},
                                               field='value', expected_before=5.0)), t)
        self.assertRefused('stat_not_damage', result)

    def test_before_value_mismatch_refused(self):
        self.assertRefused('before_value_mismatch:installed=5000:expected=4000',
                           self.run_override(spec(damage(expected_before=4000))))

    def test_unlinked_or_missing_rows_refused(self):
        self.assertRefused('damage_row_not_linked_to_ability', self.run_override(spec(damage(), ability_key='test_other')))
        self.assertRefused('row_not_found', self.run_override(spec(damage(match={'key': 'test_missing'}))))
        self.assertRefused('ability_not_installed', self.run_override(spec(damage(), ability_key='test_absent')))

    def test_incomplete_or_unsafe_spec_refused(self):
        self.assertRefused('spec_nothing_enabled', self.run_override(spec()))
        self.assertRefused('spec_missing:damage.expected_before', self.run_override(spec(damage(expected_before=None))))
        self.assertRefused('spec_missing:evidence', self.run_override(spec(damage(), evidence=None)))
        self.assertRefused('spec_damage_value_out_of_range', self.run_override(spec(damage(value=-5000))))
        self.assertRefused('spec_damage_value_out_of_range', self.run_override(spec(damage(op='multiply', value=3))))
        self.assertRefused('spec_unknown_operation', self.run_override(spec(damage(op='set'))))
        self.assertRefused('spec_match_must_be_key_fields', self.run_override(spec(damage(
            table=STATS, match={'phase': 'test_rage_phase'}, field='value'))))
        self.assertRefused('spec_missing:morale.precedent', self.run_override(spec(morale_spec=morale(precedent={}))))

    def test_no_game_data_refused_not_raised(self):
        self.assertRefused('game_data_unavailable', A.build_ability_override(spec=spec(damage()), environ={}))


if __name__ == '__main__':
    unittest.main()
