"""Rage of Lu Bu damage buff: a guarded, local-derived single-row override.

Disabled until references/ability_buff_v028.json names the record found by
'python tools/inspect_local_db.py ability' on the gaming PC. When enabled, the
build reads the CURRENT effective row from the installed data (never from the
repository), multiplies exactly one damage field by the multiplier (1.25 =
+25%), checks that every other field (cooldown, duration, radius, ...) is
unchanged, and packs that single row as db/<table>/@fgll_v028_rage.

It refuses, and the build continues without it, when:
  * the spec is incomplete, the multiplier is outside (1, 2], or the
    table/field is not a known damage field (see DAMAGE_FIELDS);
  * the matched row is missing, ambiguous, or not linked to the ability;
  * the installed value differs from expected_before (data changed since the
    evidence was taken);
  * another ability uses the same phase/vortex (the change would leak to it),
    unless accept_shared lists exactly those abilities (user-accepted scope);
  * a stat-effect row's stat is not a damage stat.
Isolated clones of a shared phase/vortex are not implemented: their
references are not known until the real record is inspected.
No DLC or entitlement field is read or written.
"""
import json
import pathlib
import uuid

ROOT = pathlib.Path(__file__).resolve().parents[1]
SPEC = ROOT / 'references/ability_buff_v028.json'
FRAGMENT = '@fgll_v028_rage'
# table -> damage fields that may be scaled. Projectiles are excluded: their
# use by missile weapons is outside the inspected tables, so sharing cannot be
# ruled out yet.
DAMAGE_FIELDS = {
    'special_ability_phases_tables': {'damage_amount'},
    'special_ability_phase_stat_effects_tables': {'value'},
    'battle_vortexs_tables': {'damage', 'damage_ap'},
}
# Key fields per table (RPFM schema subset, is_key): match must name exactly these.
KEY_FIELDS = {
    'special_ability_phases_tables': {'id'},
    'special_ability_phase_stat_effects_tables': {'phase', 'stat'},
    'battle_vortexs_tables': {'vortex_key'},
}


def load_spec(path=SPEC):
    return json.loads(pathlib.Path(path).read_text(encoding='utf-8'))


def refuse(reason, **report):
    return dict(status='refused', detail=reason, files={}, report=report)


def validate_spec(spec):
    for name in ('ability_key', 'table', 'field', 'expected_before', 'evidence'):
        if spec.get(name) in (None, ''):
            return 'spec_missing:' + name
    if spec['field'] not in DAMAGE_FIELDS.get(spec['table'], ()):
        return f"not_a_damage_field:{spec['table']}.{spec['field']}"
    if not isinstance(spec.get('match'), dict) or not spec['match']:
        return 'spec_missing:match'
    if spec['table'] in KEY_FIELDS and set(spec['match']) != KEY_FIELDS[spec['table']]:
        return 'spec_match_must_be_key_fields:' + ','.join(sorted(KEY_FIELDS[spec['table']]))
    multiplier = spec.get('multiplier')
    if isinstance(multiplier, bool) or not isinstance(multiplier, (int, float)) or not 1 < multiplier <= 2:
        return 'spec_multiplier_out_of_range'
    if not isinstance(spec.get('accept_shared', []), list):
        return 'spec_accept_shared_not_list'
    return None


def linked_and_sharing(data, spec, row):
    """(linked, other abilities using the same record)."""
    ability, table = spec['ability_key'], spec['table']
    if table in ('special_ability_phases_tables', 'special_ability_phase_stat_effects_tables'):
        phase = row['id'] if table == 'special_ability_phases_tables' else row['phase']
        users = {r['special_ability'] for r, _ in data.find(
            'special_ability_to_special_ability_phase_junctions_tables', phase=phase)}
    else:
        users = {r['key'] for r, _ in data.find('unit_special_abilities_tables', vortex=row['vortex_key'])}
    return ability in users, sorted(users - {ability})


def scaled(before, multiplier, kind):
    after = before * multiplier
    if kind in ('I16', 'I32', 'I64'):
        return int(round(after))
    return float(after)


def build_ability_override(data=None, spec=None, environ=None):
    """dict(status=disabled|refused|packed, detail, files, report). Never raises."""
    try:
        return _build(data, spec, environ)
    except Exception as exc:  # unreadable pack or unexpected data: refuse, reported
        return refuse('error:' + type(exc).__name__ + ':' + str(exc)[:160])


def _build(data, spec, environ):
    spec = load_spec() if spec is None else spec
    if not spec.get('enabled'):
        return dict(status='disabled', detail='disabled:awaiting_ability_evidence', files={}, report={})
    problem = validate_spec(spec)
    if problem:
        return refuse(problem)
    if data is None:
        try:
            from game_data import open_game_data
            data = open_game_data(environ)
        except Exception as exc:
            return refuse('game_data_unavailable:' + str(exc)[:120])
    table, field = spec['table'], spec['field']
    if not data.find('unit_abilities_tables', key=spec['ability_key']):
        return refuse('ability_not_installed:' + spec['ability_key'])
    fragments = data.table(table)
    errors = [f for f in fragments if 'error' in f]
    if errors or not fragments:
        return refuse(f'{table}:not_decodable:' + (errors[0]['error'] if errors else 'not_installed'))
    found = data.find(table, **spec['match'])
    if not found:
        return refuse('row_not_found', match=spec['match'])
    effective, fragment = found[0]
    report = dict(ability=spec['ability_key'], table=table, field=field, match=spec['match'],
                  source_pack=fragment['pack'], source_is_mod=fragment['is_mod'],
                  shadowed_rows=len(found) - 1, version=fragment['version'])
    # found[0] is the effective row (mod packs first); later ones are shadowed copies.
    if not fragment['is_mod'] and any(f['is_mod'] for f in fragments):
        report.update(note='a mod pack also has this table; precedence must be checked in game')
    if table == 'special_ability_phase_stat_effects_tables' and 'damage' not in str(effective.get('stat', '')):
        return refuse('stat_not_damage:' + str(effective.get('stat')), **report)
    linked, shared = linked_and_sharing(data, spec, effective)
    report.update(shared_with=shared)
    if not linked:
        return refuse('row_not_linked_to_ability', **report)
    if shared and sorted(spec.get('accept_shared', [])) != shared:
        return refuse('shared_record:' + ','.join(shared[:4]), **report)
    before = effective[field]
    if before != spec['expected_before']:
        return refuse(f'before_value_mismatch:installed={before}:expected={spec["expected_before"]}', **report)
    kinds = dict(fragment['fields'])
    after = scaled(before, spec['multiplier'], kinds[field])
    if after == before:
        return refuse('no_change_after_rounding', **report)
    row = dict(effective)
    row[field] = after
    changed = [k for k in row if row[k] != effective[k]]
    if changed != [field]:
        return refuse('unexpected_field_change:' + ','.join(changed), **report)
    from build_mvp import encode_db
    from inspect_db import decode
    schema = {table: {fragment['version']: fragment['fields']}}
    guid = str(uuid.uuid5(uuid.NAMESPACE_URL, 'fgll/v028/rage/' + table))
    blob = encode_db(table, fragment['version'], [row], guid, fragment['flag'], schema)
    check = decode(blob, schema[table], exact=True)['rows']
    if check != [row]:
        return refuse('encode_round_trip_failed', **report)
    path = f'db/{table}/{FRAGMENT}'
    report.update(before=before, after=after, multiplier=spec['multiplier'], path=path,
                  unchanged_fields=len(row) - 1, evidence=spec['evidence'])
    return dict(status='packed', detail=f'packed:{table}.{field}:{before}->{after}', files={path: blob}, report=report)


def main():
    result = build_ability_override()
    print(json.dumps(dict(status=result['status'], detail=result['detail'], **result['report']), indent=2))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
