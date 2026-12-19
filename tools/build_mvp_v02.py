"""Build the V0.2 runtime-host campaign pack (no DB or startpos files)."""
import hashlib
import json

from audit_pack import index_pack
from build_mvp import find_collisions
from build_probe import ROOT, pack_bytes

SCRIPT_PATH = 'script/campaign/mod/zzzz_fgll_190_v02.lua'
OUTPUT_NAME = 'fgll_190_mvp_v02.pack'
MODULES = [
    ('fgll_config', 'campaigns/flying_general/config_v02.lua'),
    ('fgll_state', 'core/state.lua'),
    ('fgll_character_guard', 'systems/character_guard.lua'),
    ('fgll_diplomacy_reconcile', 'systems/diplomacy_reconcile.lua'),
    ('fgll_landless_survival', 'systems/landless_survival.lua'),
    ('fgll_start_guard', 'systems/start_guard.lua'),
    ('fgll_mvp_adapter', 'adapters/three_kingdoms_mvp.lua'),
    ('fgll_host_transition_adapter', 'adapters/three_kingdoms_host_transition.lua'),
]


def build_script_v02():
    chunks = ['-- Flying General V0.2 host build: generated; edit src/, not this file.\n']
    for name, relative in MODULES:
        source = (ROOT / 'src' / relative).read_text(encoding='utf-8')
        chunks.append(f'local {name} = (function()\n{source}\nend)()\n')
    chunks.append((ROOT / 'src/bootstrap_v02_host_transition.lua').read_text(encoding='utf-8'))
    chunks.append((ROOT / 'src/bootstrap_mvp.lua').read_text(encoding='utf-8'))
    script = '\n'.join(chunks)
    script = script.replace('[FGLL 190 MVP]', '[FGLL 190 V02]')
    script = script.replace('fgll_190_retain_companion', 'fgll_v02_retain_companion')
    script = script.replace('fgll_190_bootstrap_turn_start', 'fgll_v02_bootstrap_turn_start')
    return script.encode('utf-8')


def build_artifact_v02():
    script = build_script_v02()
    files = {SCRIPT_PATH: script}
    collisions = find_collisions(files.keys())
    if collisions:
        raise ValueError('Virtual path collision: ' + json.dumps(collisions))
    return files


def main():
    files = build_artifact_v02()
    build = ROOT / 'build/mvp_v02'
    dist = ROOT / 'dist'
    build.mkdir(parents=True, exist_ok=True)
    dist.mkdir(exist_ok=True)
    (build / 'zzzz_fgll_190_v02.lua').write_bytes(files[SCRIPT_PATH])
    output = dist / OUTPUT_NAME
    output.write_bytes(pack_bytes(files))
    indexed = index_pack(output)
    if sorted(e['path'] for e in indexed['entries']) != sorted(files):
        raise ValueError('V0.2 pack index does not match virtual paths')
    with output.open('rb') as stream:
        for entry in indexed['entries']:
            stream.seek(entry['offset'])
            if stream.read(entry['size']) != files[entry['path']]:
                raise ValueError('V0.2 pack round-trip failed for ' + entry['path'])

    report = {
        'artifact': OUTPUT_NAME,
        'stage': 'V0.2 runtime-host prototype; runtime untested; not deployed',
        'sha256': hashlib.sha256(output.read_bytes()).hexdigest(),
        'bytes': output.stat().st_size,
        'virtual_paths': sorted(files),
        'host_faction': '3k_main_faction_gao_gan',
        'enemy_faction': '3k_main_faction_dong_zhuo',
        'settlement_recipient': '3k_main_faction_yuan_shao',
        'characters': [
            '3k_main_template_historical_lu_bu_hero_fire',
            '3k_main_template_historical_lady_diao_chan_hero_water',
            '3k_main_template_historical_gao_shun_hero_fire',
        ],
        'database_or_startpos_files': [],
        'reuses_v01_modules': True,
        'dlc_ownership_bypassed': False,
        'overrides_190_expanded': [],
        'runtime_tested': False,
        'deployed': False,
    }
    (dist / 'mvp-v02-build.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
