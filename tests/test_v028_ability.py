"""V0.2.8 Rage of Lu Bu override guard (tools/ability_override.py).

Synthetic packs only: ability keys, phases and numbers are invented for the
test. Passing proves the guard refuses unsafe or unverified changes and
touches exactly one field; it does not identify the real ability, which is
pending evidence from 'python tools/inspect_local_db.py ability'.
"""
import json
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
            'special_ability_phases_tables': 33, 'special_ability_phase_stat_effects_tables': 3,
            'battle_vortexs_tables': 15}


def row(table, **values):
    defaults = {'StringU8': '', 'StringU16': '', 'Boolean': False, 'I16': 0, 'I32': 0, 'I64': 0,
                'F32': 0.0, 'F64': 0.0, 'OptionalStringU8': None, 'OptionalStringU16': None}
    out = {name: defaults[kind] for name, kind in SCHEMA[table][VERSIONS[table]]}
    assert not set(values) - set(out), set(values) - set(out)
    out.update(values)
    return out


def tables(shared=False, stat='test_melee_damage_stat'):
    t = {
        'unit_abilities_tables': [row('unit_abilities_tables', key='test_rage'),
                                  row('unit_abilities_tables', key='test_other')],
        'unit_special_abilities_tables': [row('unit_special_abilities_tables', key='test_rage', vortex='test_vortex'),
                                          row('unit_special_abilities_tables', key='test_other')],
        'special_ability_to_special_ability_phase_junctions_tables': [
            row('special_ability_to_special_ability_phase_junctions_tables', special_ability='test_rage',
                phase='test_phase', order=1)],
        'special_ability_phases_tables': [row('special_ability_phases_tables', id='test_phase', duration=12.0,
                                              damage_amount=40, ability_recharge_change=0.0)],
        'special_ability_phase_stat_effects_tables': [
            row('special_ability_phase_stat_effects_tables', phase='test_phase', stat=stat, value=20.0, how='add'),
            row('special_ability_phase_stat_effects_tables', phase='test_phase', stat='test_speed', value=5.0,
                how='add')],
        'battle_vortexs_tables': [row('battle_vortexs_tables', vortex_key='test_vortex', damage=100, damage_ap=30,
                                      duration=6.0, goal_radius=15.0)],
    }
    if shared:
        t['special_ability_to_special_ability_phase_junctions_tables'].append(
            row('special_ability_to_special_ability_phase_junctions_tables', special_ability='test_other',
                phase='test_phase', order=1))
        t['unit_special_abilities_tables'][1]['vortex'] = 'test_vortex'
    return t


def spec(**override):
    base = dict(enabled=True, ability_key='test_rage', table='special_ability_phases_tables',
                match={'id': 'test_phase'}, field='damage_amount', expected_before=40, multiplier=1.25,
                accept_shared=[], evidence='synthetic test')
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

    def run_override(self, t=None, **spec_override):
        return A.build_ability_override(self.data(t or tables()), spec(**spec_override))

    def assertRefused(self, prefix, result):
        self.assertEqual(result['status'], 'refused', result)
        self.assertEqual(result['files'], {})
        self.assertTrue(result['detail'].startswith(prefix), result['detail'])

    def test_committed_spec_is_disabled_and_holds_no_row(self):
        committed = A.load_spec()
        self.assertFalse(committed['enabled'])
        self.assertEqual(committed['multiplier'], 1.25)
        self.assertEqual(A.build_ability_override(spec=committed)['status'], 'disabled')

    def test_phase_damage_scaled_and_nothing_else(self):
        result = self.run_override()
        self.assertEqual(result['status'], 'packed', result)
        self.assertEqual(result['detail'], 'packed:special_ability_phases_tables.damage_amount:40->50')
        (path, blob), = result['files'].items()
        self.assertEqual(path, 'db/special_ability_phases_tables/@fgll_v028_rage')
        rows = decode(blob, SCHEMA['special_ability_phases_tables'], exact=True)['rows']
        original = tables()['special_ability_phases_tables'][0]
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]['damage_amount'], 50)
        self.assertEqual({k: v for k, v in rows[0].items() if k != 'damage_amount'},
                         {k: v for k, v in original.items() if k != 'damage_amount'})
        self.assertEqual(result['report']['before'], 40)
        self.assertEqual(result['report']['after'], 50)

    def test_vortex_and_damage_stat(self):
        vortex = self.run_override(table='battle_vortexs_tables', match={'vortex_key': 'test_vortex'},
                                   field='damage', expected_before=100)
        self.assertEqual(vortex['detail'], 'packed:battle_vortexs_tables.damage:100->125')
        stat = self.run_override(table='special_ability_phase_stat_effects_tables',
                                 match={'phase': 'test_phase', 'stat': 'test_melee_damage_stat'},
                                 field='value', expected_before=20.0)
        self.assertEqual(stat['detail'], 'packed:special_ability_phase_stat_effects_tables.value:20.0->25.0')

    def test_cooldown_duration_radius_fields_refused(self):
        for table, field in (('special_ability_phases_tables', 'duration'),
                             ('special_ability_phases_tables', 'ability_recharge_change'),
                             ('battle_vortexs_tables', 'goal_radius'),
                             ('unit_special_abilities_tables', 'splash_attack_damage')):
            self.assertRefused('not_a_damage_field', self.run_override(table=table, field=field))

    def test_non_damage_stat_refused(self):
        result = self.run_override(table='special_ability_phase_stat_effects_tables',
                                   match={'phase': 'test_phase', 'stat': 'test_speed'}, field='value',
                                   expected_before=5.0)
        self.assertRefused('stat_not_damage', result)

    def test_shared_phase_refused_unless_scope_accepted(self):
        self.assertRefused('shared_record:test_other', self.run_override(tables(shared=True)))
        accepted = self.run_override(tables(shared=True), accept_shared=['test_other'])
        self.assertEqual(accepted['status'], 'packed')
        self.assertEqual(accepted['report']['shared_with'], ['test_other'])

    def test_shared_vortex_refused(self):
        result = self.run_override(tables(shared=True), table='battle_vortexs_tables',
                                   match={'vortex_key': 'test_vortex'}, field='damage', expected_before=100)
        self.assertRefused('shared_record:test_other', result)

    def test_before_value_mismatch_refused(self):
        self.assertRefused('before_value_mismatch:installed=40:expected=41', self.run_override(expected_before=41))

    def test_unlinked_or_missing_rows_refused(self):
        self.assertRefused('row_not_linked_to_ability', self.run_override(ability_key='test_other'))
        self.assertRefused('row_not_found', self.run_override(match={'id': 'test_missing'}))
        self.assertRefused('ability_not_installed', self.run_override(ability_key='test_absent'))

    def test_incomplete_or_unsafe_spec_refused(self):
        self.assertRefused('spec_missing:expected_before', self.run_override(expected_before=None))
        self.assertRefused('spec_missing:evidence', self.run_override(evidence=None))
        self.assertRefused('spec_multiplier_out_of_range', self.run_override(multiplier=3))
        self.assertRefused('spec_multiplier_out_of_range', self.run_override(multiplier=0.8))
        self.assertRefused('spec_match_must_be_key_fields', self.run_override(
            table='special_ability_phase_stat_effects_tables', match={'phase': 'test_phase'}, field='value'))

    def test_no_game_data_refused_not_raised(self):
        result = A.build_ability_override(spec=spec(), environ={})
        self.assertRefused('game_data_unavailable', result)


if __name__ == '__main__':
    unittest.main()
