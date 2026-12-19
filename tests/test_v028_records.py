"""V0.2.8 player-facing records: generation and evidence gates.

Synthetic packs only: every row, key and text below is invented for the test
(no game data). They exercise tools/records_v028.py through the real pack
indexer (audit_pack), DB decoder (inspect_db) and loc codec (game_data).
Passing here proves the gates and encoders agree with each other and with the
pinned RPFM schema subset, not that the installed game accepts the records:
that is what the gates check on the gaming PC.
"""
import pathlib
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from build_mvp import encode_db
from build_mvp_v028 import SCRIPT_PATH, build_files_v028
from build_probe import pack_bytes
from game_data import GameData, Pack, decode_loc, encode_loc
from inspect_db import decode, schemas
import records_v028 as R

SCHEMA = schemas(ROOT / 'references/schema_subset_3k.ron')
EMPLOYERS = ['3k_main_faction_cao_cao', '3k_main_faction_liu_bei', '3k_main_faction_sun_jian',
             '3k_main_faction_yuan_shao']
VERSIONS = {'dilemmas_tables': 5, 'cdir_events_dilemma_choice_details_tables': 2,
            'cdir_events_dilemma_payloads_tables': 2, 'cdir_events_dilemma_option_junctions_tables': 2,
            'incidents_tables': 5, 'cdir_events_incident_payloads_tables': 1,
            'effect_bundles_tables': 3, 'factions_tables': 41}


def row(table, version, **values):
    defaults = {'StringU8': '', 'StringU16': '', 'Boolean': False, 'I16': 0, 'I32': 0, 'I64': 0,
                'F32': 0.0, 'F64': 0.0, 'OptionalStringU8': None, 'OptionalStringU16': None}
    out = {name: defaults[kind] for name, kind in SCHEMA[table][version]}
    unknown = set(values) - set(out)
    assert not unknown, unknown
    out.update(values)
    return out


def fixture_tables():
    t = {}
    t['dilemmas_tables'] = [
        row('dilemmas_tables', 5, generate=False, key='test_ref_dilemma', ui_image='test_image_d',
            prioritized=True, event_category='test_category'),
        row('dilemmas_tables', 5, generate=False, key='test_paid_dilemma'),
        row('dilemmas_tables', 5, generate=True, key='test_random_dilemma'),
    ]
    t['cdir_events_dilemma_choice_details_tables'] = [
        row('cdir_events_dilemma_choice_details_tables', 2, choice_key=c, dilemma_key=d)
        for d in ('test_ref_dilemma', 'test_paid_dilemma') for c in ('FIRST', 'SECOND')]
    t['cdir_events_dilemma_payloads_tables'] = [
        row('cdir_events_dilemma_payloads_tables', 2, choice_key='FIRST', dilemma_key='test_paid_dilemma',
            id=1, payload_key='TEST_PAYLOAD', value='1')]
    t['cdir_events_dilemma_option_junctions_tables'] = [
        row('cdir_events_dilemma_option_junctions_tables', 2, dilemma_key='test_paid_dilemma', id=1,
            option_key='TEST_OPTION')]
    t['incidents_tables'] = [
        row('incidents_tables', 5, generate=False, key='test_ref_incident', ui_image='test_image_i',
            prioritised=False),
        row('incidents_tables', 5, generate=False, key='test_paid_incident')]
    t['cdir_events_incident_payloads_tables'] = [
        row('cdir_events_incident_payloads_tables', 1, id=1, incident_key='test_paid_incident',
            payload_key='TEST_PAYLOAD', value='1')]
    t['effect_bundles_tables'] = [
        row('effect_bundles_tables', 3, key=R.REFERENCE_BUNDLE, ui_icon='test_icon.png',
            bundle_target='test_target', icon_supplement_colour_type='test_colour',
            show_in_generic_bundle_display=True)]
    t['factions_tables'] = [row('factions_tables', 41, key=k) for k in EMPLOYERS + ['3k_main_faction_gao_gan']]
    return t


def fixture_loc():
    keys = ['dilemmas_localised_title_test_ref_dilemma', 'dilemmas_localised_description_test_ref_dilemma',
            'incidents_localised_title_test_ref_incident', 'incidents_localised_description_test_ref_incident',
            'effect_bundles_localised_title_' + R.REFERENCE_BUNDLE,
            'effect_bundles_localised_description_' + R.REFERENCE_BUNDLE]
    for c in ('FIRST', 'SECOND'):
        keys.append('cdir_events_dilemma_choice_details_localised_choice_title_test_ref_dilemma' + c)
        keys.append('cdir_events_dilemma_choice_details_localised_choice_label_test_ref_dilemma' + c)
    return [(k, 'test text', False) for k in keys]


class Fixture:
    """Writes synthetic base/mod packs to a temp folder and opens them read-only."""

    def __init__(self, tables=None, loc=None, extra_files=None, loc_version=1, versions=None):
        self.tmp = tempfile.TemporaryDirectory()
        tables = fixture_tables() if tables is None else tables
        versions = dict(VERSIONS, **(versions or {}))
        files = {}
        for table, rows in tables.items():
            files[f'db/{table}/data__'] = encode_db(table, versions[table], rows, 'test-guid', True, SCHEMA)
        files['text/db/test_base.loc'] = encode_loc(fixture_loc() if loc is None else loc, loc_version)
        files.update(extra_files or {})
        path = pathlib.Path(self.tmp.name) / 'test_base.pack'
        path.write_bytes(pack_bytes(files))
        self.data = GameData([Pack(path.name, path, False)], SCHEMA)

    def close(self):
        self.tmp.cleanup()


class RecordsV028(unittest.TestCase):
    def build(self, **fixture_args):
        fixture = Fixture(**fixture_args)
        self.addCleanup(fixture.close)
        return R.build_records(fixture.data)

    def test_plan_matches_runtime_keys_and_config_numbers(self):
        config, story = R.load_content()
        plan = R.plan_records(config, story)
        rec, emp = config['mvp']['records'], config['mvp']['employment']
        dilemmas = {d['key'] for d in plan['dilemmas']}
        incidents = {i['key'] for i in plan['incidents']}
        bundles = {b['key'] for b in plan['bundles']}
        self.assertEqual(dilemmas, {rec['offer_prefix'] + e['id'] for e in emp['employers']} | {rec['review']})
        expected = {rec['story']['red_hare_prefix'] + e['id'] + s for e in emp['employers'] for s in ('_d', '_g')}
        expected |= {rec['story'][k] for k in ('spear', 'silver', 'letter', 'contract_ended')}
        self.assertEqual(incidents, expected)
        self.assertEqual(bundles, {rec['status_prefix'] + e['id'] for e in emp['employers']}
                         | {rec['status_unemployed']})
        text = {k: v for k, v in plan['loc']}
        offer = text['dilemmas_localised_description_' + rec['offer_prefix'] + 'cao_cao']
        self.assertIn('1500 gold', offer)
        self.assertIn('not part of this contract', offer)
        oath_end = text[R.LOC_PATTERNS['choice_label'].format(dilemma=rec['review'], choice='FIRST')]
        self.assertIn(f"{emp['rehire_cooldown']} turns", oath_end)
        self.assertIn('No other penalty', oath_end)
        red_hare = text['incidents_localised_description_' + rec['story']['red_hare_prefix'] + 'liu_bei_d']
        self.assertIn('Diaochan', red_hare)
        self.assertIn('Terms agreed with Liu Bei: 1500 gold', red_hare)
        self.assertNotIn('Diaochan', text['incidents_localised_description_'
                                          + rec['story']['red_hare_prefix'] + 'liu_bei_g'])
        unemployed = text['effect_bundles_localised_description_' + rec['status_unemployed']]
        self.assertIn('700 gold per turn for at most 5 turns', unemployed)
        silver = text['incidents_localised_description_' + rec['story']['silver']]
        self.assertNotRegex(silver, r'\d+ gold')  # narrative only; the contract system pays
        for value in text.values():
            self.assertNotIn('{', value)

    def test_all_gates_pass_and_records_decode(self):
        result = self.build()
        self.assertTrue(result['packed'], result['report']['failures'])
        files = result['files']
        self.assertEqual(sorted(files), sorted(['db/dilemmas_tables/fgll_v028',
                                                'db/cdir_events_dilemma_choice_details_tables/fgll_v028',
                                                'db/incidents_tables/fgll_v028',
                                                'db/effect_bundles_tables/fgll_v028', 'text/db/fgll_v028.loc']))
        dilemmas = decode(files['db/dilemmas_tables/fgll_v028'], SCHEMA['dilemmas_tables'], exact=True)
        self.assertEqual(len(dilemmas['rows']), 5)
        self.assertTrue(all(r['generate'] is False for r in dilemmas['rows']))
        self.assertEqual({r['ui_image'] for r in dilemmas['rows']}, {'test_image_d'})
        self.assertEqual({r['event_category'] for r in dilemmas['rows']}, {'test_category'})
        choices = decode(files['db/cdir_events_dilemma_choice_details_tables/fgll_v028'],
                         SCHEMA['cdir_events_dilemma_choice_details_tables'], exact=True)
        self.assertEqual(len(choices['rows']), 10)
        incidents = decode(files['db/incidents_tables/fgll_v028'], SCHEMA['incidents_tables'], exact=True)
        self.assertEqual(len(incidents['rows']), 12)
        self.assertEqual({r['prioritised'] for r in incidents['rows']}, {False})
        bundles = decode(files['db/effect_bundles_tables/fgll_v028'], SCHEMA['effect_bundles_tables'], exact=True)
        self.assertEqual({(r['ui_icon'], r['bundle_target']) for r in bundles['rows']},
                         {('test_icon.png', 'test_target')})
        loc = decode_loc(files['text/db/fgll_v028.loc'])
        self.assertEqual(loc['version'], 1)
        self.assertEqual(len(loc['entries']), 64)
        self.assertIn('packed:dilemmas=5', result['detail'])
        self.assertEqual(result['report']['reused']['dilemma']['source'], 'test_ref_dilemma')

    def test_no_game_data_builds_script_only(self):
        result = R.build_records(environ={})
        self.assertFalse(result['packed'])
        self.assertEqual(result['detail'], 'game_data_unavailable')
        files = build_files_v028(result)
        self.assertEqual(list(files), [SCRIPT_PATH])
        self.assertIn(b'local fgll_records = {packed = false, detail = "game_data_unavailable"}',
                      files[SCRIPT_PATH])

    def test_packed_build_tells_the_script(self):
        result = self.build()
        files = build_files_v028(result)
        self.assertEqual(len(files), 6)
        self.assertIn(b'local fgll_records = {packed = true, detail = "packed:', files[SCRIPT_PATH])

    def assertGateFails(self, prefix, **fixture_args):
        result = self.build(**fixture_args)
        self.assertFalse(result['packed'])
        self.assertEqual(result['files'], {})
        self.assertTrue(any(f.startswith(prefix) for f in result['report']['failures']),
                        result['report']['failures'])
        self.assertTrue(result['detail'].startswith('gate_failed:'))

    def test_missing_first_second_choices_fail(self):
        tables = fixture_tables()
        tables['cdir_events_dilemma_choice_details_tables'] = [
            row('cdir_events_dilemma_choice_details_tables', 2, choice_key='OPTION_A', dilemma_key='test_ref_dilemma')]
        self.assertGateFails('dilemma:no_scripted_reference', tables=tables)

    def test_unconfirmed_loc_pattern_fails(self):
        loc = [e for e in fixture_loc() if not e[0].startswith('incidents_')]
        self.assertGateFails('incident:no_scripted_reference_with_loc_patterns', loc=loc)

    def test_every_dilemma_with_payload_fails(self):
        tables = fixture_tables()
        tables['cdir_events_dilemma_payloads_tables'].append(row(
            'cdir_events_dilemma_payloads_tables', 2, choice_key='FIRST', dilemma_key='test_ref_dilemma',
            id=2, payload_key='TEST_PAYLOAD', value='1'))
        self.assertGateFails('dilemma:no_installed_scripted_dilemma_without_payload', tables=tables)

    def test_missing_employer_faction_fails(self):
        tables = fixture_tables()
        tables['factions_tables'] = [r for r in tables['factions_tables'] if r['key'] != EMPLOYERS[1]]
        self.assertGateFails('factions:missing:3k_main_faction_liu_bei', tables=tables)

    def test_undecodable_loc_fails(self):
        self.assertGateFails('loc:decode_failed', extra_files={'text/db/test_broken.loc': b'\xff\xfeLOC\x00junk'})

    def test_mixed_loc_versions_fail(self):
        other = encode_loc([('test_other', 'x', False)], 2)
        self.assertGateFails('loc:versions_', extra_files={'text/db/test_other.loc': other})

    def test_unfillable_table_version_fails(self):
        tables = fixture_tables()
        tables['incidents_tables'] = [row('incidents_tables', 1, generate=False, key='test_ref_incident')]
        self.assertGateFails('incidents_tables:v1_fields_not_fillable:should_apply_payloads',
                             tables=tables, versions={'incidents_tables': 1})

    def test_key_clash_fails(self):
        tables = fixture_tables()
        tables['incidents_tables'].append(row('incidents_tables', 5, generate=False, key='fgll_v028_story_spear'))
        self.assertGateFails('keys:already_installed:fgll_v028_story_spear', tables=tables)

    def test_missing_reference_bundle_fails(self):
        tables = fixture_tables()
        tables['effect_bundles_tables'] = [row('effect_bundles_tables', 3, key='test_other_bundle')]
        self.assertGateFails('bundle:reference_missing', tables=tables)

    def test_missing_table_fails(self):
        tables = fixture_tables()
        del tables['cdir_events_incident_payloads_tables']
        self.assertGateFails('cdir_events_incident_payloads_tables:not_installed', tables=tables)


class RecordsV028Errors(unittest.TestCase):
    def test_unreadable_pack_fails_closed(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        path = pathlib.Path(tmp.name) / 'test_broken.pack'
        path.write_bytes(b'NOTAPACK' + bytes(40))
        result = R.build_records(GameData([Pack(path.name, path, False)], SCHEMA))
        self.assertFalse(result['packed'])
        self.assertEqual(result['detail'], 'gate_error')
        self.assertTrue(result['report']['failures'][0].startswith('gate_error:'))


if __name__ == '__main__':
    unittest.main()
