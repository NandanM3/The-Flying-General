"""Rage of Lu Bu: guarded, local-derived ability overrides (damage + morale).

User request (2026-12-19): Rage of Lu Bu deals +5000 damage and also causes
morale damage. Disabled until references/ability_buff_v028.json names the
record found by 'python tools/inspect_local_db.py ability' on the gaming PC.
When enabled, the build reads the CURRENT effective rows from the installed
data (never from the repository) and packs at most:
  * damage: the one identified damage field changed by the spec's operation
    ('add' 5000, or 'multiply'), every other field (cooldown, duration,
    radius, ...) checked unchanged;
  * morale: one new stat-effect row on the ability's own phase whose stat and
    'how' are copied from an installed precedent row that already uses a
    morale stat; the value keeps the precedent's sign convention.
Rows go into db/<table>/@fgll_v028_rage. Nothing is invented: keys, stat
names and before-values all come from installed data and are checked.

It refuses (and the build continues without any of it) when:
  * the spec is incomplete, the operation is unknown or the amount is not
    positive, or the table/field is not a known damage field;
  * a row is missing, not linked to the ability, or its installed value
    differs from expected_before (data changed since the evidence);
  * the morale precedent is missing or not a morale stat, the value's sign
    differs from the precedent's, the phase already has that stat, or the
    phase does not affect enemies only (morale damage must not hit allies);
  * the scope differs from accept_scope. Scope lists every land unit with the
    ability, every effect that grants it and every other ability sharing the
    changed phase or vortex: the user accepts it explicitly.
No DLC or entitlement field is read or written.

'python tools/ability_override.py --preview' runs every check except
'enabled' and accept_scope and prints the planned change and the scope for
the user to accept; it packs nothing.
"""
import argparse
import json
import pathlib
import uuid

ROOT = pathlib.Path(__file__).resolve().parents[1]
SPEC = ROOT / 'references/ability_buff_v028.json'
FRAGMENT = '@fgll_v028_rage'
# table -> fields that carry damage. Projectiles stay excluded: their use by
# missile weapons is outside the inspected tables.
DAMAGE_FIELDS = {
    'special_ability_phases_tables': {'damage_amount'},
    'special_ability_phase_stat_effects_tables': {'value'},
    'battle_vortexs_tables': {'damage', 'damage_ap'},
    'unit_special_abilities_tables': {'splash_attack_damage'},
}
# Key fields per table (RPFM schema subset): match must name exactly these.
KEY_FIELDS = {
    'special_ability_phases_tables': {'id'},
    'special_ability_phase_stat_effects_tables': {'phase', 'stat'},
    'battle_vortexs_tables': {'vortex_key'},
    'unit_special_abilities_tables': {'key'},
}
STAT_TABLE = 'special_ability_phase_stat_effects_tables'
OPERATIONS = ('add', 'multiply')


class Refused(Exception):
    pass


def load_spec(path=SPEC):
    return json.loads(pathlib.Path(path).read_text(encoding='utf-8'))


def number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def validate_spec(spec):
    for name in ('ability_key', 'evidence'):
        if spec.get(name) in (None, ''):
            raise Refused('spec_missing:' + name)
    damage, morale = spec.get('damage') or {}, spec.get('morale') or {}
    if not damage.get('enabled') and not morale.get('enabled'):
        raise Refused('spec_nothing_enabled')
    if damage.get('enabled'):
        for name in ('table', 'field', 'expected_before'):
            if damage.get(name) in (None, ''):
                raise Refused('spec_missing:damage.' + name)
        if damage['field'] not in DAMAGE_FIELDS.get(damage['table'], ()):
            raise Refused(f"not_a_damage_field:{damage['table']}.{damage['field']}")
        if not isinstance(damage.get('match'), dict) or set(damage['match']) != KEY_FIELDS[damage['table']]:
            raise Refused('spec_match_must_be_key_fields:' + ','.join(sorted(KEY_FIELDS[damage['table']])))
        if damage.get('op') not in OPERATIONS:
            raise Refused('spec_unknown_operation')
        value = damage.get('value')
        if not number(value) or value <= 0 or (damage['op'] == 'multiply' and not 1 < value <= 2):
            raise Refused('spec_damage_value_out_of_range')
    if morale.get('enabled'):
        for name in ('phase', 'value'):
            if morale.get(name) in (None, ''):
                raise Refused('spec_missing:morale.' + name)
        precedent = morale.get('precedent') or {}
        if not precedent.get('phase') or not precedent.get('stat'):
            raise Refused('spec_missing:morale.precedent')
        if not number(morale['value']) or morale['value'] == 0:
            raise Refused('spec_morale_value_invalid')
    if not isinstance(spec.get('accept_scope', []), list):
        raise Refused('spec_accept_scope_not_list')


def effective(data, table, **match):
    found = data.find(table, **match)
    if not found:
        raise Refused(f'row_not_found:{table}:' + ','.join(f'{k}={v}' for k, v in sorted(match.items())))
    return found[0]


def ability_phases(data, ability):
    return {r['phase'] for r, _ in data.find('special_ability_to_special_ability_phase_junctions_tables',
                                             special_ability=ability)}


def scope_of(data, ability, phases=(), vortexes=()):
    scope = {'land_unit:' + r['land_unit'] for r, _ in data.find('land_units_to_unit_abilites_junctions_tables',
                                                                ability=ability)}
    scope |= {'effect:' + r['effect'] for r, _ in data.find('effect_bonus_value_unit_ability_junctions_tables',
                                                           unit_ability=ability)}
    for phase in phases:
        scope |= {'ability:' + r['special_ability'] for r, _ in data.find(
            'special_ability_to_special_ability_phase_junctions_tables', phase=phase) if r['special_ability'] != ability}
    for vortex in vortexes:
        scope |= {'ability:' + r['key'] for r, _ in data.find('unit_special_abilities_tables', vortex=vortex)
                  if r['key'] != ability}
    return sorted(scope)


def plan_damage(data, spec, report):
    damage, ability = spec['damage'], spec['ability_key']
    table, field = damage['table'], damage['field']
    row, fragment = effective(data, table, **damage['match'])
    phases, vortexes = [], []
    if table == 'unit_special_abilities_tables':
        linked = row['key'] == ability
    elif table == 'battle_vortexs_tables':
        own = data.find('unit_special_abilities_tables', key=ability)
        linked = bool(own) and own[0][0].get('vortex') == row['vortex_key']
        vortexes = [row['vortex_key']]
    else:
        phase = row['id'] if table == 'special_ability_phases_tables' else row['phase']
        linked = phase in ability_phases(data, ability)
        phases = [phase]
        if table == STAT_TABLE and 'damage' not in str(row.get('stat', '')):
            raise Refused('stat_not_damage:' + str(row.get('stat')))
    if not linked:
        raise Refused('damage_row_not_linked_to_ability')
    before = row[field]
    if before != damage['expected_before']:
        raise Refused(f'before_value_mismatch:installed={before}:expected={damage["expected_before"]}')
    kind = dict(fragment['fields'])[field]
    after = before + damage['value'] if damage['op'] == 'add' else before * damage['value']
    after = int(round(after)) if kind in ('I16', 'I32', 'I64') else float(after)
    if after == before:
        raise Refused('no_change_after_rounding')
    new = dict(row)
    new[field] = after
    if [k for k in new if new[k] != row[k]] != [field]:
        raise Refused('unexpected_field_change')
    report['damage'] = dict(table=table, field=field, match=damage['match'], op=damage['op'],
                            value=damage['value'], before=before, after=after, source_pack=fragment['pack'],
                            shadowed_rows=len(data.find(table, **damage['match'])) - 1)
    return table, fragment, new, phases, vortexes


def plan_morale(data, spec, report):
    morale, ability = spec['morale'], spec['ability_key']
    phase = morale['phase']
    if phase not in ability_phases(data, ability):
        raise Refused('morale_phase_not_linked_to_ability')
    phase_row, _ = effective(data, 'special_ability_phases_tables', id=phase)
    if phase_row.get('affects_enemies') is not True or phase_row.get('affects_allies') is not False:
        raise Refused('morale_phase_not_enemy_only:affects_enemies=%s:affects_allies=%s'
                      % (phase_row.get('affects_enemies'), phase_row.get('affects_allies')))
    precedent = morale['precedent']
    prec, fragment = effective(data, STAT_TABLE, phase=precedent['phase'], stat=precedent['stat'])
    if 'morale' not in prec['stat']:
        raise Refused('precedent_not_morale_stat:' + prec['stat'])
    if (prec['value'] < 0) != (morale['value'] < 0):
        raise Refused(f'morale_sign_differs_from_precedent:precedent={prec["value"]}')
    if data.find(STAT_TABLE, phase=phase, stat=prec['stat']):
        raise Refused('morale_stat_already_on_phase')
    extra = set(prec) - {'phase', 'value', 'stat', 'how'}
    if extra:
        raise Refused('stat_effect_fields_unexpected:' + ','.join(sorted(extra)))
    row = dict(prec)
    row.update(phase=phase, value=float(morale['value']))
    report['morale'] = dict(phase=phase, stat=row['stat'], how=row['how'], value=row['value'],
                            precedent=dict(phase=precedent['phase'], value=prec['value'], how=prec['how']))
    return fragment, row


def summary(report):
    parts = []
    if 'damage' in report:
        d = report['damage']
        parts.append(f"damage:{d['field']}:{d['before']}->{d['after']}")
    if 'morale' in report:
        parts.append(f"morale:{report['morale']['stat']}:{report['morale']['value']}")
    return ';'.join(parts)


def build_ability_override(data=None, spec=None, environ=None, preview=False):
    """dict(status=disabled|refused|preview|packed, detail, files, report). Never raises.

    preview: ignore 'enabled' and accept_scope, pack nothing, report the plan and scope.
    """
    report = {}
    try:
        spec = load_spec() if spec is None else spec
        if not spec.get('enabled') and not preview:
            return dict(status='disabled', detail='disabled:awaiting_ability_evidence', files={}, report={})
        validate_spec(spec)
        if data is None:
            try:
                from game_data import open_game_data
                data = open_game_data(environ)
            except Exception as exc:
                raise Refused('game_data_unavailable:' + str(exc)[:120])
        ability = spec['ability_key']
        if not data.find('unit_abilities_tables', key=ability):
            raise Refused('ability_not_installed:' + ability)
        report['ability'] = ability
        rows_by_table, fragments, phases, vortexes = {}, {}, [], []
        if (spec.get('damage') or {}).get('enabled'):
            table, fragment, row, d_phases, d_vortexes = plan_damage(data, spec, report)
            rows_by_table.setdefault(table, []).append(row)
            fragments[table] = fragment
            phases += d_phases
            vortexes += d_vortexes
        if (spec.get('morale') or {}).get('enabled'):
            fragment, row = plan_morale(data, spec, report)
            rows_by_table.setdefault(STAT_TABLE, []).append(row)
            fragments.setdefault(STAT_TABLE, fragment)
            phases.append(spec['morale']['phase'])
        scope = scope_of(data, ability, phases, vortexes)
        report['scope'] = scope
        if preview:
            report['scope_accepted'] = sorted(spec.get('accept_scope', [])) == scope
            return dict(status='preview', detail='preview:' + summary(report), files={}, report=report)
        if sorted(spec.get('accept_scope', [])) != scope:
            raise Refused('scope_not_accepted:' + ';'.join(scope)[:200])
        from build_mvp import encode_db
        from inspect_db import decode
        files = {}
        for table, rows in sorted(rows_by_table.items()):
            fragment = fragments[table]
            schema = {table: {fragment['version']: fragment['fields']}}
            guid = str(uuid.uuid5(uuid.NAMESPACE_URL, 'fgll/v028/rage/' + table))
            blob = encode_db(table, fragment['version'], rows, guid, fragment['flag'], schema)
            if decode(blob, schema[table], exact=True)['rows'] != rows:
                raise Refused('encode_round_trip_failed:' + table)
            files[f'db/{table}/{FRAGMENT}'] = blob
        report.update(paths=sorted(files), evidence=spec['evidence'])
        return dict(status='packed', detail='packed:' + summary(report), files=files, report=report)
    except Refused as exc:
        return dict(status='refused', detail=str(exc), files={}, report=report)
    except Exception as exc:  # unreadable pack or unexpected data: refuse, reported
        return dict(status='refused', detail='error:' + type(exc).__name__ + ':' + str(exc)[:160], files={},
                    report=report)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--preview', action='store_true',
                        help='check the spec against installed data and print the plan and scope; packs nothing')
    args = parser.parse_args()
    result = build_ability_override(preview=args.preview)
    print(json.dumps(dict(status=result['status'], detail=result['detail'], **result['report']), indent=2))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
