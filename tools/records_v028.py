"""Generate V0.2.8 player-facing records, gated by local evidence.

Records: one offer dilemma per employer (FIRST accept / SECOND decline), the
contract-review dilemma ("The Weight of an Oath"), story incidents, one
contract-ended notice, status effect bundles (no effects) and their English
localisation. Every number in the text comes from config_v028 (stipend,
review, rehire, decline, support), so the text matches what the script pays.

Nothing is packed unless every gate below passes against the INSTALLED game
data (read-only, tools/game_data.py). A failed gate leaves the records out
and the build reports why; the script then runs without UI (fgll_records.packed
= false) and only logs what it would show.
  1 each written table exists in the installed data at a version our pinned
    schema knows, and installed fragments of that version decode cleanly;
  2 installed .loc files decode with our codec; our file goes in their folder;
  3 loc key patterns are confirmed on installed generate=false records:
    dilemmas_localised_title_<key>, incidents_localised_title_<key>,
    effect_bundles_localised_title_<key> and
    cdir_events_dilemma_choice_details_localised_choice_title_<dilemma><choice>;
  4 installed choice keys include FIRST and SECOND;
  5 some installed generate=false dilemmas/incidents have no payload rows and
    some have no option-junction rows (we write neither);
  6 every employer faction key exists in the installed factions table;
  7 none of our record keys already exists;
  8 the reference faction bundle (3k_dlc04_effect_bundle_free_force) decodes:
    its icon, target and display fields are reused for our status bundles;
    the reference dilemma/incident ui_image is reused likewise.
"""
import pathlib
import uuid

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
CONFIG = ROOT / 'src/campaigns/flying_general/config_v028.lua'
STORY = ROOT / 'src/campaigns/flying_general/story_v028.lua'
FILE_STEM = 'fgll_v028'
REFERENCE_BUNDLE = '3k_dlc04_effect_bundle_free_force'
CHOICE_KEYS = ('FIRST', 'SECOND')
TABLES = ('dilemmas_tables', 'cdir_events_dilemma_choice_details_tables',
          'incidents_tables', 'effect_bundles_tables')
LOC_PATTERNS = {
    'dilemma_title': 'dilemmas_localised_title_{key}',
    'dilemma_description': 'dilemmas_localised_description_{key}',
    'choice_title': 'cdir_events_dilemma_choice_details_localised_choice_title_{dilemma}{choice}',
    'choice_label': 'cdir_events_dilemma_choice_details_localised_choice_label_{dilemma}{choice}',
    'incident_title': 'incidents_localised_title_{key}',
    'incident_description': 'incidents_localised_description_{key}',
    'bundle_title': 'effect_bundles_localised_title_{key}',
    'bundle_description': 'effect_bundles_localised_description_{key}',
}


def to_python(value):
    if hasattr(value, 'items') and not isinstance(value, (str, bytes, dict)):
        items = dict(value.items())
        if items and all(isinstance(k, int) for k in items):
            return [to_python(items[i]) for i in sorted(items)]
        return {k: to_python(v) for k, v in items.items()}
    return value


def load_content():
    lua = LuaRuntime(unpack_returned_tuples=True)
    config = to_python(lua.execute(CONFIG.read_text(encoding='utf-8')))
    story = to_python(lua.execute(STORY.read_text(encoding='utf-8')))
    return config, story


def fill(text, values):
    out = text
    for name, value in values.items():
        out = out.replace('{' + name + '}', str(value))
    if '{' in out or '}' in out:
        raise ValueError('Unfilled placeholder in: ' + out[:80])
    return out


def plan_records(config, story):
    """Pure: keys, rows (schema-independent dicts) and loc entries."""
    mvp = config['mvp']
    emp, rec = mvp['employment'], mvp['records']
    stipends = sorted({e['stipend'] for e in emp['employers']})
    common = dict(review=emp['review_interval'], rehire=emp['rehire_cooldown'],
                  decline=emp['decline_cooldown'],
                  support_amount=emp['support']['amount'], support_turns=emp['support']['max_turns'],
                  stipend_any=stipends[0] if len(stipends) == 1 else 'the agreed')
    dilemmas, incidents, bundles = [], [], []
    loc = []

    def dilemma(key, title, body, choices):
        dilemmas.append(dict(key=key, title=title, body=body, choices=sorted(choices)))
        loc.append((LOC_PATTERNS['dilemma_title'].format(key=key), title))
        loc.append((LOC_PATTERNS['dilemma_description'].format(key=key), body))
        for choice in CHOICE_KEYS:
            loc.append((LOC_PATTERNS['choice_title'].format(dilemma=key, choice=choice), choices[choice]['title']))
            loc.append((LOC_PATTERNS['choice_label'].format(dilemma=key, choice=choice), choices[choice]['label']))

    def incident(key, title, body):
        incidents.append(dict(key=key, title=title, body=body))
        loc.append((LOC_PATTERNS['incident_title'].format(key=key), title))
        loc.append((LOC_PATTERNS['incident_description'].format(key=key), body))

    def bundle(key, title, body):
        bundles.append(dict(key=key, title=title, body=body))
        loc.append((LOC_PATTERNS['bundle_title'].format(key=key), title))
        loc.append((LOC_PATTERNS['bundle_description'].format(key=key), body))

    ui, st = story['ui'], story['story']
    for employer in emp['employers']:
        values = dict(common, employer=employer['name'], stipend=employer['stipend'])
        choices = {c: {k: fill(v, values) for k, v in ui['offer']['choices'][c].items()} for c in CHOICE_KEYS}
        dilemma(rec['offer_prefix'] + employer['id'], fill(ui['offer']['title'], values),
                fill(ui['offer']['body'], values), choices)
        bundle(rec['status_prefix'] + employer['id'], fill(ui['status_serving']['title'], values),
               fill(ui['status_serving']['body'], values))
        terms = fill(st['red_hare']['terms'], values)
        incident(rec['story']['red_hare_prefix'] + employer['id'] + '_d', st['red_hare']['title'],
                 st['red_hare']['body_with_diaochan'] + '\n\n' + terms)
        incident(rec['story']['red_hare_prefix'] + employer['id'] + '_g', st['red_hare']['title'],
                 st['red_hare']['body_without_diaochan'] + '\n\n' + terms)
    oath = st['oath']
    choices = {c: {k: fill(v, common) for k, v in oath['choices'][c].items()} for c in CHOICE_KEYS}
    dilemma(rec['review'], oath['title'], oath['body'], choices)
    bundle(rec['status_unemployed'], fill(ui['status_unemployed']['title'], common),
           fill(ui['status_unemployed']['body'], common))
    incident(rec['story']['spear'], st['spear']['title'], st['spear']['body'])
    incident(rec['story']['silver'], st['silver']['title'], st['silver']['body'])
    incident(rec['story']['letter'], st['letter']['title'], st['letter']['body'])
    incident(rec['story']['contract_ended'], ui['contract_ended']['title'], ui['contract_ended']['body'])
    keys = [d['key'] for d in dilemmas] + [i['key'] for i in incidents] + [b['key'] for b in bundles]
    if len(keys) != len(set(keys)) or len({k for k, _ in loc}) != len(loc):
        raise ValueError('Duplicate record or loc key')
    return dict(dilemmas=dilemmas, incidents=incidents, bundles=bundles, loc=loc,
                employers=[e['key'] for e in emp['employers']])


# ------------------------------------------------------------------ gates

# Values this builder can supply; an installed table version with any other
# field fails the gate instead of being guessed.
FILLABLE = {
    'dilemmas_tables': {'generate', 'key', 'localised_description', 'localised_title', 'ui_image',
                        'prioritized', 'event_category', 'sound_popup_override', 'sound_click_override'},
    'cdir_events_dilemma_choice_details_tables': {'choice_key', 'dilemma_key',
                                                  'display_dilemma_choice_if_ceo_active', 'required_ceos'},
    'incidents_tables': {'generate', 'key', 'ui_image', 'prioritised', 'event_category'},
    'effect_bundles_tables': {'key', 'localised_description', 'localised_title', 'ui_icon', 'bundle_target',
                              'icon_supplement_colour_type', 'show_in_generic_bundle_display'},
}
EVIDENCE_TABLES = ('cdir_events_dilemma_payloads_tables', 'cdir_events_dilemma_option_junctions_tables',
                   'cdir_events_incident_payloads_tables', 'factions_tables')


class Gate:
    def __init__(self):
        self.failures, self.facts = [], []

    def check(self, condition, failure, fact=None):
        if not condition:
            self.failures.append(failure)
        elif fact:
            self.facts.append(fact)
        return bool(condition)


def table_version(data, table, gate):
    """Installed version (base packs preferred), header flag and fields."""
    fragments = data.table(table)
    if not gate.check(bool(fragments), f'{table}:not_installed'):
        return None
    decoded = [f for f in fragments if 'rows' in f]
    pool = [f for f in decoded if not f['is_mod']] or decoded
    versions = sorted({f['version'] for f in pool})
    if not gate.check(len(versions) == 1, f'{table}:installed_versions_{versions or "none_decode"}'):
        return None
    version = versions[0]
    errors = [f for f in fragments if 'error' in f]
    gate.check(not errors, f'{table}:fragment_decode_error:{errors[0]["error"] if errors else ""}',
               f'{table}=v{version} ({len(decoded)} fragments)')
    flags = {f['flag'] for f in pool}
    gate.check(len(flags) == 1, f'{table}:inconsistent_header_flag')
    fields = data.schema[table][version]
    return dict(version=version, flag=flags.pop() if len(flags) == 1 else True, fields=fields)


def evaluate(data, plan):
    """Run the evidence gates against installed data. Returns (ok, gate, ctx)."""
    gate = Gate()
    ctx = {'tables': {}}
    for table in TABLES + EVIDENCE_TABLES:
        info = table_version(data, table, gate)
        if info and table in TABLES:
            unknown = sorted({name for name, _ in info['fields']} - FILLABLE[table])
            if gate.check(not unknown, f'{table}:v{info["version"]}_fields_not_fillable:{",".join(unknown)}'):
                ctx['tables'][table] = info

    loc = data.loc()
    gate.check(bool(loc['files']), 'loc:no_installed_loc_files')
    gate.check(not loc['errors'], 'loc:decode_failed:' + (
        f'{loc["errors"][0][0]}:{loc["errors"][0][1]}:{loc["errors"][0][2]}' if loc['errors'] else ''),
        f'loc decodes ({len(loc["files"])} files)')
    versions = sorted(loc['versions'])
    if gate.check(len(versions) == 1, f'loc:versions_{versions}', f'loc version {versions[0] if versions else ""}'):
        ctx['loc_version'] = versions[0]
    folders = {}
    for _, path in loc['files']:
        folder = path.rsplit('/', 1)[0] if '/' in path else ''
        folders[folder] = folders.get(folder, 0) + 1
    ctx['loc_folder'] = max(sorted(folders), key=folders.get) if folders else None
    gate.check(ctx['loc_folder'] is not None and ctx['loc_folder'].lower().startswith('text/'),
               f'loc:unexpected_folder:{ctx["loc_folder"]}', f'loc folder {ctx["loc_folder"]}')
    entries = loc['entries']

    choices = [r for r, _ in data.rows('cdir_events_dilemma_choice_details_tables')]
    choice_sets = {}
    for c in choices:
        choice_sets.setdefault(c['dilemma_key'], set()).add(c['choice_key'])
    scripted_dilemmas = sorted((r for r, _ in data.rows('dilemmas_tables') if r.get('generate') is False),
                               key=lambda r: r['key'])
    scripted_incidents = sorted((r for r, _ in data.rows('incidents_tables') if r.get('generate') is False),
                                key=lambda r: r['key'])
    payloads = {r['dilemma_key'] for r, _ in data.rows('cdir_events_dilemma_payloads_tables')}
    options = {r['dilemma_key'] for r, _ in data.rows('cdir_events_dilemma_option_junctions_tables')}
    incident_payloads = {r['incident_key'] for r, _ in data.rows('cdir_events_incident_payloads_tables')}

    def has(pattern, **names):
        return LOC_PATTERNS[pattern].format(**names) in entries

    ref_dilemma = next((r for r in scripted_dilemmas
                        if set(CHOICE_KEYS) <= choice_sets.get(r['key'], set())
                        and has('dilemma_title', key=r['key']) and has('dilemma_description', key=r['key'])
                        and all(has('choice_title', dilemma=r['key'], choice=c)
                                and has('choice_label', dilemma=r['key'], choice=c) for c in CHOICE_KEYS)), None)
    gate.check(ref_dilemma is not None, 'dilemma:no_scripted_reference_with_FIRST_SECOND_and_loc_patterns',
               'dilemma + choice loc patterns confirmed on ' + (ref_dilemma or {}).get('key', ''))
    ref_incident = next((r for r in scripted_incidents if has('incident_title', key=r['key'])
                         and has('incident_description', key=r['key'])), None)
    gate.check(ref_incident is not None, 'incident:no_scripted_reference_with_loc_patterns',
               'incident loc patterns confirmed on ' + (ref_incident or {}).get('key', ''))
    bundle_rows = data.find('effect_bundles_tables', key=REFERENCE_BUNDLE)
    gate.check(bool(bundle_rows), 'bundle:reference_missing:' + REFERENCE_BUNDLE)
    gate.check(has('bundle_title', key=REFERENCE_BUNDLE) and has('bundle_description', key=REFERENCE_BUNDLE),
               'bundle:loc_pattern_unconfirmed', 'bundle loc patterns confirmed on ' + REFERENCE_BUNDLE)
    gate.check(any(r['key'] not in payloads and r['key'] not in options and choice_sets.get(r['key'])
                   for r in scripted_dilemmas),
               'dilemma:no_installed_scripted_dilemma_without_payload_and_option_rows',
               'scripted dilemmas without payload/option rows exist')
    gate.check(any(r['key'] not in incident_payloads for r in scripted_incidents),
               'incident:no_installed_scripted_incident_without_payload_rows',
               'scripted incidents without payload rows exist')
    factions = {r['key'] for r, _ in data.rows('factions_tables')}
    missing = [k for k in plan['employers'] if k not in factions]
    gate.check(not missing, 'factions:missing:' + ','.join(missing), 'employer factions present')
    installed = ({r['key'] for r, _ in data.rows('dilemmas_tables')}
                 | {r['key'] for r, _ in data.rows('incidents_tables')}
                 | {r['key'] for r, _ in data.rows('effect_bundles_tables')})
    ours = ([d['key'] for d in plan['dilemmas']] + [i['key'] for i in plan['incidents']]
            + [b['key'] for b in plan['bundles']])
    clashes = [k for k in ours if k in installed]
    gate.check(not clashes, 'keys:already_installed:' + ','.join(clashes[:3]))
    loc_clashes = [k for k, _ in plan['loc'] if k in entries]
    gate.check(not loc_clashes, 'loc:keys_already_installed:' + ','.join(loc_clashes[:3]))
    ctx['reference'] = dict(dilemma=ref_dilemma, incident=ref_incident,
                            bundle=bundle_rows[0][0] if bundle_rows else None)
    return not gate.failures, gate, ctx


# ------------------------------------------------------------------ encode

def encode_records(plan, ctx, encode_db):
    """encode_db(table, version, rows, guid, flag, schema) -> bytes. Returns ({path: bytes}, rows, reused)."""
    ref, tables = ctx['reference'], ctx['tables']
    d_ref, i_ref, b_ref = ref['dilemma'], ref['incident'], ref['bundle']
    # Presentation values are copied from installed reference rows, never invented.
    reused = dict(
        dilemma=dict(source=d_ref['key'], ui_image=d_ref['ui_image'], prioritized=d_ref['prioritized'],
                     event_category=d_ref['event_category']),
        incident=dict(source=i_ref['key'], ui_image=i_ref['ui_image'], prioritised=i_ref['prioritised'],
                      event_category=i_ref['event_category']),
        bundle=dict(source=b_ref['key'], ui_icon=b_ref['ui_icon'], bundle_target=b_ref['bundle_target'],
                    icon_supplement_colour_type=b_ref.get('icon_supplement_colour_type'),
                    show_in_generic_bundle_display=b_ref.get('show_in_generic_bundle_display')))
    rows = {t: [] for t in TABLES}

    def add(table, values):
        fields = tables[table]['fields']
        rows[table].append({name: values[name] for name, _ in fields})

    for d in plan['dilemmas']:
        add('dilemmas_tables', dict(
            generate=False, key=d['key'], localised_description=d['body'], localised_title=d['title'],
            ui_image=d_ref['ui_image'], prioritized=d_ref['prioritized'], event_category=d_ref['event_category'],
            sound_popup_override=None, sound_click_override=None))
        for choice in CHOICE_KEYS:
            add('cdir_events_dilemma_choice_details_tables', dict(
                choice_key=choice, dilemma_key=d['key'],
                display_dilemma_choice_if_ceo_active=False, required_ceos=None))
    for i in plan['incidents']:
        add('incidents_tables', dict(generate=False, key=i['key'], ui_image=i_ref['ui_image'],
                                     prioritised=i_ref['prioritised'], event_category=i_ref['event_category']))
    for b in plan['bundles']:
        add('effect_bundles_tables', dict(
            key=b['key'], localised_description=b['body'], localised_title=b['title'], ui_icon=b_ref['ui_icon'],
            bundle_target=b_ref['bundle_target'],
            icon_supplement_colour_type=b_ref.get('icon_supplement_colour_type'),
            show_in_generic_bundle_display=b_ref.get('show_in_generic_bundle_display')))
    files = {}
    schema = {t: {tables[t]['version']: tables[t]['fields']} for t in TABLES}
    for table in TABLES:
        info = tables[table]
        guid = str(uuid.uuid5(uuid.NAMESPACE_URL, 'fgll/' + FILE_STEM + '/' + table))
        files[f'db/{table}/{FILE_STEM}'] = encode_db(table, info['version'], rows[table], guid, info['flag'], schema)
    return files, rows, reused


def loc_path(ctx):
    return ctx['loc_folder'].rstrip('/') + '/' + FILE_STEM + '.loc'


def build_records(data=None, environ=None):
    """Plan, gate and encode. Returns dict(packed, detail, files, report). Never raises on missing evidence."""
    from build_mvp import encode_db
    from game_data import decode_loc, encode_loc, open_game_data
    config, story = load_content()
    plan = plan_records(config, story)
    report = dict(dilemmas=len(plan['dilemmas']), incidents=len(plan['incidents']),
                  bundles=len(plan['bundles']), loc_entries=len(plan['loc']))
    try:
        data = data if data is not None else open_game_data(environ)
    except Exception as exc:
        return dict(packed=False, detail='game_data_unavailable', files={},
                    report=dict(report, failures=['game_data_unavailable:' + str(exc)[:160]], facts=[]))
    try:
        ok, gate, ctx = evaluate(data, plan)
    except Exception as exc:  # unreadable pack or unexpected data: fail closed, reported
        return dict(packed=False, detail='gate_error', files={},
                    report=dict(report, failures=['gate_error:' + type(exc).__name__ + ':' + str(exc)[:160]], facts=[]))
    report.update(failures=gate.failures, facts=gate.facts)
    if not ok:
        return dict(packed=False, detail='gate_failed:' + gate.failures[0][:120], files={}, report=report)
    try:
        files, rows, reused = encode_records(plan, ctx, encode_db)
        loc_bytes = encode_loc([(k, v, False) for k, v in plan['loc']], ctx['loc_version'])
        decode_loc(loc_bytes)  # strict self-check
    except Exception as exc:
        return dict(packed=False, detail='encode_error', files={},
                    report=dict(report, failures=['encode_error:' + type(exc).__name__ + ':' + str(exc)[:160]]))
    files[loc_path(ctx)] = loc_bytes
    report.update(reused=reused, versions={t: ctx['tables'][t]['version'] for t in TABLES},
                  loc_path=loc_path(ctx), loc_version=ctx['loc_version'], paths=sorted(files))
    return dict(packed=True, detail='packed:' + ','.join(
        f'{t.replace("_tables", "")}={len(rows[t])}' for t in TABLES), files=files, report=report)


def main(argv=None):
    import argparse
    import json
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--text', action='store_true', help='print the generated text only (no game data)')
    args = parser.parse_args(argv)
    if args.text:
        plan = plan_records(*load_content())
        for key, text in plan['loc']:
            print(f'{key}\n    {text}')
        return 0
    result = build_records()
    print(json.dumps(dict(packed=result['packed'], detail=result['detail'], **result['report']), indent=2))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
