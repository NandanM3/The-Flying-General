"""Read-only, targeted DB/localisation evidence from the installed game (gaming PC).

Prints short facts for review; writes nothing; never prints absolute paths.
The output quotes a handful of proprietary rows and strings: review it, keep
it local, and share only the sections requested in HANDOVER.md.

Usage (PowerShell, after setting FGLL_LOCAL_DATA or FGLL_GAME_DATA):
    python tools/inspect_local_db.py versions
    python tools/inspect_local_db.py formats
    python tools/inspect_local_db.py events [--dilemma KEY] [--incident KEY] [--bundle KEY]
    python tools/inspect_local_db.py factions --keys k1,k2
    python tools/inspect_local_db.py ability [--text "Rage of" --text "Lü Bu" ...] [--key-contains lu_bu] [--key KEY]
    python tools/inspect_local_db.py stats --contains morale
    python tools/inspect_local_db.py eventkeys --contains gao_gan
"""
import argparse
import collections
import sys

from game_data import open_game_data

EVENT_TABLES = [
    'dilemmas_tables', 'cdir_events_dilemma_choice_details_tables',
    'cdir_events_dilemma_option_junctions_tables', 'cdir_events_dilemma_payloads_tables',
    'incidents_tables', 'cdir_events_incident_option_junctions_tables',
    'cdir_events_incident_payloads_tables', 'effect_bundles_tables',
    'effect_bundles_to_effects_junctions_tables', 'factions_tables',
]
ABILITY_TABLES = [
    'unit_abilities_tables', 'unit_special_abilities_tables',
    'special_ability_to_special_ability_phase_junctions_tables', 'special_ability_phases_tables',
    'special_ability_phase_stat_effects_tables', 'special_ability_phase_attribute_effects_tables',
    'battle_vortexs_tables', 'projectiles_tables',
    'effect_bonus_value_unit_ability_junctions_tables',
    'effect_bonus_value_special_ability_phase_record_junctions_tables',
    'land_units_to_unit_abilites_junctions_tables', 'unit_set_unit_ability_junctions_tables',
    'special_ability_groups_to_unit_abilities_junctions_tables',
]
DEFAULT_BUNDLE = '3k_dlc04_effect_bundle_free_force'
LIST_LIMIT = 20


def short(value, width=90):
    text = repr(value) if not isinstance(value, str) else value
    text = text.replace('\n', ' ').replace('\r', ' ')
    return text if len(text) <= width else text[:width] + '...'


def row_line(row, fields=None):
    names = fields or list(row)
    return ' '.join(f'{name}={short(row.get(name), 60)}' for name in names)


def source(fragment):
    return f"{fragment['pack']}:{fragment['file']}"


def print_rows(title, found, limit=LIST_LIMIT):
    print(f'### {title}: {len(found)} row(s)')
    for row, fragment in found[:limit]:
        print(f'  [{source(fragment)}] {row_line(row)}')
    if len(found) > limit:
        print(f'  ... {len(found) - limit} more')


# ---------------------------------------------------------------- versions

def cmd_versions(data, args):
    print('# table versions in installed packs (schema = references/schema_subset_3k.ron)')
    for table in EVENT_TABLES + ABILITY_TABLES:
        fragments = data.table(table)
        versions = collections.Counter(f.get('version') for f in fragments)
        known = sorted(data.schema.get(table, {}))
        print(f'## {table}: files={len(fragments)} versions={dict(versions)} schema_versions={known}')
        for fragment in fragments[:6]:
            status = f"rows={len(fragment['rows'])}" if 'rows' in fragment else 'ERROR ' + fragment['error']
            print(f"  {source(fragment)} v={fragment.get('version')} {status}")
        if len(fragments) > 6:
            errors = sum(1 for f in fragments if 'error' in f)
            print(f'  ... {len(fragments) - 6} more files, {errors} decode errors in total')


# ---------------------------------------------------------------- formats

def cmd_formats(data, args):
    loc = data.loc()
    print(f"# localisation: files={len(loc['files'])} decoded_keys={len(loc['entries'])} "
          f"decode_errors={len(loc['errors'])}")
    prefixes = collections.Counter('/'.join(path.split('/')[:-1]) for _, path in loc['files'])
    print('## loc folders:', dict(prefixes.most_common(6)))
    for label, path, error in loc['errors'][:5]:
        print(f'  ERROR {label}:{path}: {error}')
    for pack in data.packs:
        for entry in pack.entries:
            if entry['path'].lower().endswith('.loc'):
                head = pack.read(entry)[:14]
                print(f"## first loc header {pack.label}:{entry['path']}: {head.hex()}")
                return


# ---------------------------------------------------------------- events

def loc_keys_containing(data, key, limit=12):
    entries = data.loc()['entries']
    found = sorted(k for k in entries if k.endswith(key) or (key in k))
    return [(k, 'text' if entries[k][0] else 'EMPTY') for k in found[:limit]], len(found)


def pick_reference_dilemma(data):
    choices = collections.Counter(r['dilemma_key'] for r, _ in data.rows('cdir_events_dilemma_choice_details_tables'))
    for row, _ in sorted(data.rows('dilemmas_tables'), key=lambda item: item[0]['key']):
        if row.get('generate') is False and choices[row['key']] >= 2:
            return row['key']
    return None


def pick_reference_incident(data):
    for row, _ in sorted(data.rows('incidents_tables'), key=lambda item: item[0]['key']):
        if row.get('generate') is False:
            return row['key']
    return None


def summary_counts(data):
    dilemmas = [r for r, _ in data.rows('dilemmas_tables')]
    scripted = {r['key'] for r in dilemmas if r.get('generate') is False}
    payloads = collections.Counter(r['dilemma_key'] for r, _ in data.rows('cdir_events_dilemma_payloads_tables'))
    options = collections.Counter(r['dilemma_key'] for r, _ in data.rows('cdir_events_dilemma_option_junctions_tables'))
    choice_keys = collections.Counter(r['choice_key'] for r, _ in data.rows('cdir_events_dilemma_choice_details_tables'))
    option_keys = collections.Counter(r['option_key'] for r, _ in data.rows('cdir_events_dilemma_option_junctions_tables')
                                      if r['dilemma_key'] in scripted)
    payload_keys = collections.Counter(r['payload_key'] for r, _ in data.rows('cdir_events_dilemma_payloads_tables')
                                       if r['dilemma_key'] in scripted)
    print(f'## dilemmas: total={len(dilemmas)} generate_false={len(scripted)} '
          f'generate_false_without_payload_rows={sum(1 for k in scripted if payloads[k] == 0)} '
          f'generate_false_without_option_rows={sum(1 for k in scripted if options[k] == 0)}')
    print('## choice_key values:', dict(choice_keys.most_common(8)))
    print('## option_key values on generate=false dilemmas:', dict(option_keys.most_common(10)))
    print('## payload_key values on generate=false dilemmas:', dict(payload_keys.most_common(10)))
    incidents = [r for r, _ in data.rows('incidents_tables')]
    scripted_i = {r['key'] for r in incidents if r.get('generate') is False}
    i_payloads = collections.Counter(r['incident_key'] for r, _ in data.rows('cdir_events_incident_payloads_tables'))
    print(f'## incidents: total={len(incidents)} generate_false={len(scripted_i)} '
          f'generate_false_without_payload_rows={sum(1 for k in scripted_i if i_payloads[k] == 0)}')


def cmd_events(data, args):
    summary_counts(data)
    dilemma = args.dilemma or pick_reference_dilemma(data)
    print(f'# reference dilemma: {dilemma}')
    if dilemma:
        print_rows('dilemmas_tables', data.find('dilemmas_tables', key=dilemma))
        print_rows('choice details', data.find('cdir_events_dilemma_choice_details_tables', dilemma_key=dilemma))
        print_rows('option junctions', data.find('cdir_events_dilemma_option_junctions_tables', dilemma_key=dilemma))
        print_rows('payloads', data.find('cdir_events_dilemma_payloads_tables', dilemma_key=dilemma))
        keys, total = loc_keys_containing(data, dilemma)
        print(f'### loc keys containing the dilemma key: {total}')
        for key, state in keys:
            print(f'  {key} ({state})')
    incident = args.incident or pick_reference_incident(data)
    print(f'# reference incident: {incident}')
    if incident:
        print_rows('incidents_tables', data.find('incidents_tables', key=incident))
        print_rows('option junctions', data.find('cdir_events_incident_option_junctions_tables', incident_key=incident))
        print_rows('payloads', data.find('cdir_events_incident_payloads_tables', incident_key=incident))
        keys, total = loc_keys_containing(data, incident)
        print(f'### loc keys containing the incident key: {total}')
        for key, state in keys:
            print(f'  {key} ({state})')
    bundle = args.bundle or DEFAULT_BUNDLE
    print(f'# reference effect bundle: {bundle}')
    print_rows('effect_bundles_tables', data.find('effect_bundles_tables', key=bundle))
    print_rows('effects in bundle', data.find('effect_bundles_to_effects_junctions_tables', effect_bundle_key=bundle))
    keys, total = loc_keys_containing(data, bundle)
    print(f'### loc keys containing the bundle key: {total}')
    for key, state in keys:
        print(f'  {key} ({state})')


# ---------------------------------------------------------------- factions

def cmd_factions(data, args):
    wanted = [k.strip() for k in args.keys.split(',') if k.strip()]
    present = {r['key']: f for r, f in data.rows('factions_tables')}
    for key in wanted:
        fragment = present.get(key)
        print(f'{key}: ' + (f'present [{source(fragment)}]' if fragment else 'MISSING'))


# ---------------------------------------------------------------- ability

def find_ability_keys_by_key(data, fragment):
    keys = sorted({r['key'] for r, _ in data.rows('unit_abilities_tables') if fragment in r['key']})
    entries = data.loc()['entries']
    print(f'### unit_abilities keys containing {fragment!r}: {len(keys)}')
    for key in keys[:LIST_LIMIT * 2]:
        name = entries.get('unit_abilities_onscreen_name_' + key)
        print(f'  {key} = ' + (short(name[0], 60) if name else '(no loc name in scanned packs)'))
    return keys


def find_ability_keys(data, text):
    entries = data.loc()['entries']
    needle = text.lower()
    hits = sorted((k, v[0], v[1]) for k, v in entries.items() if needle in v[0].lower())
    print(f'### loc entries whose text contains {text!r}: {len(hits)}')
    for key, value, label in hits[:LIST_LIMIT]:
        print(f'  [{label}] {key} = {short(value, 80)}')
    prefix = 'unit_abilities_onscreen_name_'
    return sorted({k[len(prefix):] for k, _, _ in hits if k.startswith(prefix)})


def describe_ability(data, key):
    entries = data.loc()['entries']
    print(f'# ability {key}')
    for loc_key in ('unit_abilities_onscreen_name_' + key, 'unit_abilities_tooltip_text_' + key):
        value = entries.get(loc_key)
        print(f'  loc {loc_key} = ' + (short(value[0], 200) if value else 'MISSING'))
    print_rows('unit_abilities_tables', data.find('unit_abilities_tables', key=key))
    special = data.find('unit_special_abilities_tables', key=key)
    print_rows('unit_special_abilities_tables', special)
    junctions = data.find('special_ability_to_special_ability_phase_junctions_tables', special_ability=key)
    print_rows('phase junctions', junctions)
    for junction, _ in junctions:
        phase = junction['phase']
        print_rows(f'phase {phase}', data.find('special_ability_phases_tables', id=phase))
        print_rows(f'phase {phase} stat effects', data.find('special_ability_phase_stat_effects_tables', phase=phase))
        print_rows(f'phase {phase} attribute effects',
                   data.find('special_ability_phase_attribute_effects_tables', phase=phase))
        shared = [(r, f) for r, f in data.find('special_ability_to_special_ability_phase_junctions_tables', phase=phase)
                  if r['special_ability'] != key]
        print_rows(f'SHARING: other abilities using phase {phase}', shared)
        print_rows(f'SHARING: effects modifying phase {phase}',
                   data.find('effect_bonus_value_special_ability_phase_record_junctions_tables',
                             special_ability_phase=phase))
    for row, _ in special[:1]:
        if row.get('vortex'):
            print_rows(f"vortex {row['vortex']}", data.find('battle_vortexs_tables', vortex_key=row['vortex']))
            print_rows('SHARING: other abilities using this vortex',
                       [(r, f) for r, f in data.find('unit_special_abilities_tables', vortex=row['vortex']) if r['key'] != key])
        if row.get('activated_projectile'):
            print_rows(f"projectile {row['activated_projectile']}",
                       data.find('projectiles_tables', key=row['activated_projectile']))
            print_rows('SHARING: other abilities using this projectile',
                       [(r, f) for r, f in data.find('unit_special_abilities_tables',
                                                     activated_projectile=row['activated_projectile']) if r['key'] != key])
    print_rows('SHARING: land units with this ability', data.find('land_units_to_unit_abilites_junctions_tables', ability=key))
    print_rows('SHARING: effects granting this ability', data.find('effect_bonus_value_unit_ability_junctions_tables', unit_ability=key))
    print_rows('SHARING: unit sets with this ability', data.find('unit_set_unit_ability_junctions_tables', unit_ability=key))
    print_rows('SHARING: ability groups', data.find('special_ability_groups_to_unit_abilities_junctions_tables', unit_ability=key))
    print_rows('related: abilities superseding this one', data.find('unit_abilities_tables', supersedes_ability=key))
    print_rows('related: abilities overpowering into this one', data.find('unit_abilities_tables', overpower_option=key))


def cmd_ability(data, args):
    if args.key:
        keys = [args.key]
    else:
        keys = []
        for text in args.text or ['Rage of', 'Rage of Bu', 'Lü Bu', 'Lu Bu']:
            keys += [k for k in find_ability_keys(data, text) if k not in keys]
        for fragment in args.key_contains or ['lu_bu']:
            found = find_ability_keys_by_key(data, fragment)
            # Describe key matches only when their loc name mentions Rage (or no loc is scanned).
            entries = data.loc()['entries']
            for key in found:
                name = entries.get('unit_abilities_onscreen_name_' + key)
                if key not in keys and (name is None or 'rage' in name[0].lower()):
                    keys.append(key)
    if not keys:
        print('# no ability matched; rerun with --key, --text or --key-contains')
        return
    print(f'# describing {min(len(keys), args.limit)} of {len(keys)} matched abilities: {keys[:args.limit]}')
    for key in keys[:args.limit]:
        describe_ability(data, key)


# ---------------------------------------------------------------- stats

def cmd_stats(data, args):
    """Installed ability phase stats whose name contains the text (e.g. morale)."""
    rows = [(r, f) for r, f in data.rows('special_ability_phase_stat_effects_tables') if args.contains in r['stat']]
    users = {}
    for r, _ in data.rows('special_ability_to_special_ability_phase_junctions_tables'):
        users.setdefault(r['phase'], set()).add(r['special_ability'])
    phases = {r['id']: r for r, _ in data.rows('special_ability_phases_tables')}
    groups = {}
    for r, f in rows:
        groups.setdefault((r['stat'], r['how']), []).append((r, f))
    print(f'# phase stat effects whose stat contains {args.contains!r}: {len(rows)} rows, {len(groups)} stat/how pairs')
    for (stat, how), found in sorted(groups.items(), key=lambda item: -len(item[1])):
        values = sorted(r['value'] for r, _ in found)
        print(f'## stat={stat} how={how} rows={len(found)} value_min={values[0]} value_max={values[-1]}')
        for r, f in found[:5]:
            phase = phases.get(r['phase'], {})
            print(f"  [{source(f)}] phase={r['phase']} value={r['value']} "
                  f"affects_enemies={phase.get('affects_enemies')} affects_allies={phase.get('affects_allies')} "
                  f"abilities={sorted(users.get(r['phase'], []))[:3]}")


# ---------------------------------------------------------------- event keys

def cmd_eventkeys(data, args):
    """Dilemma/incident/mission-free event keys containing the text (keys and flags only)."""
    for table in ('dilemmas_tables', 'incidents_tables'):
        found = sorted({(r['key'], r.get('generate')) for r, _ in data.rows(table) if args.contains in r['key']})
        print(f'## {table}: {len(found)} key(s) containing {args.contains!r}')
        for key, generate in found[:LIST_LIMIT * 3]:
            print(f'  {key} generate={generate}')


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest='command', required=True)
    sub.add_parser('versions')
    sub.add_parser('formats')
    events = sub.add_parser('events')
    events.add_argument('--dilemma')
    events.add_argument('--incident')
    events.add_argument('--bundle')
    factions = sub.add_parser('factions')
    factions.add_argument('--keys', required=True)
    ability = sub.add_parser('ability')
    ability.add_argument('--text', action='append', help='loc text to search; repeatable')
    ability.add_argument('--key-contains', action='append', help='unit_abilities key fragment; repeatable')
    ability.add_argument('--key')
    ability.add_argument('--limit', type=int, default=8)
    stats = sub.add_parser('stats')
    stats.add_argument('--contains', default='morale')
    eventkeys = sub.add_parser('eventkeys')
    eventkeys.add_argument('--contains', required=True)
    args = parser.parse_args(argv)
    data = open_game_data()
    {'versions': cmd_versions, 'formats': cmd_formats, 'events': cmd_events,
     'factions': cmd_factions, 'ability': cmd_ability, 'stats': cmd_stats,
     'eventkeys': cmd_eventkeys}[args.command](data, args)


if __name__ == '__main__':
    sys.exit(main())
