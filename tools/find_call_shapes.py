"""Read-only finder for engine call shapes in locally extracted Lua scripts.

Run on the gaming PC only. It scans the *extracted* base-game / 190 Expanded
Lua files under the local audit root (FGLL_LOCAL_DATA, or --root) and prints
short call lines and signatures, never whole function bodies, so the output
can be reviewed and pasted back as targeted evidence. It writes nothing.

Usage:
    python tools/find_call_shapes.py [--root PATH] [--max N] [--only SECTION[,SECTION]]
    python tools/find_call_shapes.py --only gao_gan_faction_key,gao_gan_named --max 60

Copies of this project's own builds under the root (src/, build/,
snapshots/, tests/, release/, dist/) are skipped: only installed-game and
190 Expanded extracts are evidence.

Review the printed lines before sharing them; paths are printed relative to
the root so no user directory names appear.
"""
import argparse
import os
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]

# Call sites whose real argument shapes we need (one line each).
CALL_PATTERNS = [
    ('character_create_force', re.compile(r':\s*create_force\s*\(')),
    ('create_force_with_general', re.compile(r'create_force_with_general\s*\(')),
    ('create_force_with_existing_general', re.compile(r'create_force_with_existing_general\s*\(')),
    ('spawn_character_create_army_call', re.compile(r'spawn_character_create_army\s*\(')),
    ('default_force_orientation_angle', re.compile(r'default_force_orientation_angle\s*\(')),
    ('get_valid_spawn_location', re.compile(r'get_valid_spawn_location_(in_region|near)\s*\(')),
    ('set_is_deployable', re.compile(r'set_is_deployable\s*\(')),
    ('get_is_deployable_or_is_deployed', re.compile(r'(get_is_deployable|is_deployed)\s*\(')),
    ('add_existing_character_as_retinue', re.compile(r'add_existing_character_as_retinue\s*\(')),
    ('ScriptedForceCreated', re.compile(r'ScriptedForceCreated')),
    ('char_lookup_str', re.compile(r'char_lookup_str\s*\(')),
    # V0.2.7 staged opening: independence, retained army, landless gift.
    ('apply_automatic_deal_between_factions',
     re.compile(r'apply_automatic_deal_between_factions\s*\(')),
    ('vassal_declares_independence', re.compile(r'vassal_declares_independence')),
    ('can_apply_automatic_diplomatic_deal',
     re.compile(r'can_apply_automatic_diplomatic_deal\s*\(')),
    ('apply_automatic_diplomatic_deal', re.compile(r'[:.]\s*apply_automatic_diplomatic_deal\s*\(')),
    ('is_vassal', re.compile(r'[:.]\s*is_vassal\s*\(')),
    ('force_declare_war', re.compile(r'force_declare_war\s*\(')),
    ('get_modify_military_force', re.compile(r'get_modify_military_force\s*\(')),
    ('military_force_retinues', re.compile(r'military_force_retinues\s*\(')),
    ('settlement_gifted_as_if_by_payload',
     re.compile(r'settlement_gifted_as_if_by_payload\s*\(')),
    ('increase_treasury', re.compile(r'increase_treasury\s*\(')),
    # V0.2.8 employment loop, economy breakdown, Diaochan and player-facing events.
    ('trigger_dilemma', re.compile(r'trigger_dilemma\s*\(')),
    ('trigger_incident', re.compile(r'trigger_incident\s*\(')),
    ('create_dilemma_or_incident_builder', re.compile(r'create_(dilemma|incident)\s*\(')),
    ('DilemmaChoiceMadeEvent', re.compile(r'DilemmaChoiceMadeEvent')),
    ('context_choice', re.compile(r'context:choice\s*\(\s*\)')),
    ('dilemma_choice_made', re.compile(r'dilemma_choice_made\s*\(')),
    ('IncidentOccuredEvent', re.compile(r'IncidentOccuredEvent')),
    ('projected_net_income', re.compile(r'projected_net_income\s*\(')),
    ('force_upkeep', re.compile(r'[:.]\s*upkeep\s*\(')),
    ('decrease_treasury', re.compile(r'decrease_treasury\s*\(')),
    ('create_character_from_template', re.compile(r'create_character_from_template\s*\(')),
    ('faction_apply_effect_bundle', re.compile(r'modify_faction\(.*apply_effect_bundle\s*\(')),
    ('character_posts', re.compile(r'character_posts\s*\(')),
    # V0.2.8 follow-up: what 190E/base scripts do for the faction we host as
    # (scripted events, Gao Gan's own mechanic). Keys and call lines only.
    ('gao_gan_faction_key', re.compile(r'3k_main_faction_gao_gan')),
    ('gao_gan_named', re.compile(r'gao_gan(?!_faction)')),
]

# Function definitions where we need the parameter list and the engine calls
# made inside (only lines matching INNER are printed, up to INNER_LIMIT).
DEFINITIONS = [
    ('def spawn_character_create_army',
     re.compile(r'function\s+[\w.:]*spawn_character_create_army\s*\(')),
    ('def create_force_with_existing_general',
     re.compile(r'function\s+[\w.:]*create_force_with_existing_general\s*\(')),
    ('def char_lookup_str', re.compile(r'function\s+[\w.:]*char_lookup_str\s*\(')),
    ('def apply_automatic_deal_between_factions',
     re.compile(r'function\s+[\w.:]*apply_automatic_deal_between_factions\s*\(')),
    ('def force_declare_war', re.compile(r'function\s+[\w.:]*force_declare_war\s*\(')),
    ('def get_vassal_master', re.compile(r'function\s+[\w.:]*get_vassal_master\s*\(')),
    ('def trigger_dilemma', re.compile(r'function\s+[\w.:]*trigger_dilemma\s*\(')),
    ('def trigger_incident', re.compile(r'function\s+[\w.:]*trigger_incident\s*\(')),
]
INNER = re.compile(r'create_force|modify_|query_|callback|is_string|is_number|is_function'
                   r'|script_error|return|game_interface|char_lookup|deploy|spawn_location'
                   r'|orientation|unit|apply_automatic|can_apply|vassal|at_war'
                   r'|trigger_|dilemma|incident|choice')
INNER_LIMIT = 40
PROJECT_COPIES = {'src', 'build', 'snapshots', 'tests', 'release', 'dist'}

UNIT_KEY = re.compile(r'3k_\w*unit_\w+')


def configured_units():
    """Unit keys of the last army-creating config (V0.2.6), for presence checks.

    V0.2.7 creates no army; the counts stay useful for the deferred question.
    """
    config = ROOT / 'src/campaigns/flying_general/config_v026.lua'
    if not config.exists():
        return []
    return sorted(set(UNIT_KEY.findall(config.read_text(encoding='utf-8'))))


def lua_files(root):
    for path in root.rglob('*.lua'):
        try:
            if path.is_file() and path.stat().st_size < 8_000_000:
                yield path
        except OSError:
            continue


def short(line, width=220):
    line = line.strip()
    return line if len(line) <= width else line[:width] + ' ...'


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--root', default=os.environ.get('FGLL_LOCAL_DATA'),
                        help='local audit root containing extracted Lua (default FGLL_LOCAL_DATA)')
    parser.add_argument('--max', type=int, default=12, help='max call lines per pattern')
    parser.add_argument('--only', help='comma-separated section names to print (default: all)')
    args = parser.parse_args()
    if not args.root:
        sys.exit('Set FGLL_LOCAL_DATA or pass --root (the local ModLab directory).')
    root = pathlib.Path(args.root)
    if not root.is_dir():
        sys.exit('Root is not a directory.')

    calls = {name: [] for name, _ in CALL_PATTERNS}
    definitions = []
    units = configured_units()
    unit_hits = {key: 0 for key in units}
    files = 0
    only = {s.strip() for s in args.only.split(',')} if args.only else None
    for path in lua_files(root):
        rel = path.relative_to(root).as_posix()
        if rel.split('/', 1)[0] in PROJECT_COPIES:
            continue
        files += 1
        try:
            lines = path.read_text(encoding='utf-8', errors='replace').splitlines()
        except OSError:
            continue
        for number, line in enumerate(lines, 1):
            for key in units:
                if key in line:
                    unit_hits[key] += 1
            for name, pattern in CALL_PATTERNS:
                if pattern.search(line) and len(calls[name]) < args.max:
                    calls[name].append(f'{rel}:{number}: {short(line)}')
            for name, pattern in DEFINITIONS:
                if pattern.search(line):
                    inner = [f'  {rel}:{number}: {short(line)}']
                    for offset, body in enumerate(lines[number:number + 120], number + 1):
                        if re.match(r'^end\b', body):
                            inner.append(f'  {rel}:{offset}: end')
                            break
                        if INNER.search(body) and len(inner) <= INNER_LIMIT:
                            inner.append(f'  {rel}:{offset}: {short(body)}')
                    definitions.append((name, inner))

    print(f'# find_call_shapes: scanned {files} Lua files (paths relative to root)')
    for name, _ in CALL_PATTERNS:
        if only and name not in only:
            continue
        print(f'\n## {name} ({len(calls[name])} shown, max {args.max})')
        for line in calls[name] or ['  (none found)']:
            print(line if line.startswith('  ') else '  ' + line)
    if only and 'definitions' not in only:
        return
    print('\n## definitions')
    if not definitions:
        print('  (none found)')
    for name, inner in definitions:
        print(f'### {name}')
        for line in inner:
            print(line)
    if units:
        print('\n## configured unit keys: occurrences in extracted Lua')
        for key in units:
            print(f'  {key}: {unit_hits[key]}')


if __name__ == '__main__':
    main()
