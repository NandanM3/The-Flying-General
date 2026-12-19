"""Build V0.2.4 opening-fix pack; separate from and preserving earlier builds."""
import hashlib
import json

from audit_pack import index_pack
from build_mvp import find_collisions
from build_probe import ROOT, pack_bytes

SCRIPT_PATH = 'script/campaign/mod/zzzz_fgll_190_v024.lua'
OUTPUT_NAME = 'fgll_190_mvp_v024.pack'
MODULES = [
    ('fgll_config', 'campaigns/flying_general/config_v024.lua'),
    ('fgll_state', 'core/state.lua'),
    ('fgll_character_guard', 'systems/character_guard.lua'),
    ('fgll_diplomacy_reconcile', 'systems/diplomacy_reconcile.lua'),
    ('fgll_landless_survival', 'systems/landless_survival.lua'),
    ('fgll_start_guard', 'systems/start_guard.lua'),
    ('fgll_opening_sequence', 'systems/opening_sequence.lua'),
    ('fgll_momentum', 'systems/momentum.lua'),
    ('fgll_mercenary_contracts', 'systems/mercenary_contracts.lua'),
    ('fgll_patronage', 'systems/patronage.lua'),
    ('fgll_mvp_adapter', 'adapters/three_kingdoms_mvp.lua'),
    ('fgll_opening_adapter', 'adapters/three_kingdoms_opening_v024.lua'),
    ('fgll_mercenary_adapter', 'adapters/three_kingdoms_mercenary_v022.lua'),
    ('fgll_momentum_adapter', 'adapters/three_kingdoms_momentum_v023.lua'),
]


def build_script_v024():
    chunks = ['-- Flying General V0.2.4 opening-fix build (runtime untested).\n']
    for name, relative in MODULES:
        source = (ROOT / 'src' / relative).read_text(encoding='utf-8')
        chunks.append(f'local {name} = (function()\n{source}\nend)()\n')
    chunks.append((ROOT / 'src/bootstrap_v024_opening.lua').read_text(encoding='utf-8'))
    chunks.append((ROOT / 'src/bootstrap_v022_mercenary.lua').read_text(encoding='utf-8'))
    chunks.append((ROOT / 'src/bootstrap_v023_momentum.lua').read_text(encoding='utf-8'))
    chunks.append((ROOT / 'src/bootstrap_mvp.lua').read_text(encoding='utf-8'))
    script = '\n'.join(chunks)
    script = script.replace('[FGLL 190 MVP]', '[FGLL 190 V024]')
    script = script.replace('fgll_190_retain_companion', 'fgll_v024_retain_companion')
    script = script.replace('fgll_190_bootstrap_turn_start',
                            'fgll_v024_bootstrap_turn_start')
    script = script.replace('[FGLL 190 V022 MERC]', '[FGLL 190 V024 MERC]')
    script = script.replace('[FGLL 190 V023 MOMENTUM]', '[FGLL 190 V024 MOMENTUM]')
    script = script.replace('fgll_v022_mercenary_turn_start',
                            'fgll_v024_mercenary_turn_start')
    script = script.replace('fgll_v023_momentum_battle',
                            'fgll_v024_momentum_battle')
    script = script.replace('fgll_v023_momentum_turn',
                            'fgll_v024_momentum_turn')
    return script.encode('utf-8')


def main():
    files = {SCRIPT_PATH: build_script_v024()}
    collisions = find_collisions(files.keys())
    if collisions:
        raise ValueError('Virtual path collision: ' + json.dumps(collisions))
    build = ROOT / 'build/mvp_v024'
    dist = ROOT / 'dist'
    build.mkdir(parents=True, exist_ok=True)
    dist.mkdir(exist_ok=True)
    (build / 'zzzz_fgll_190_v024.lua').write_bytes(files[SCRIPT_PATH])
    output = dist / OUTPUT_NAME
    output.write_bytes(pack_bytes(files))
    indexed = index_pack(output)
    if sorted(e['path'] for e in indexed['entries']) != sorted(files):
        raise ValueError('V0.2.4 pack index mismatch')
    with output.open('rb') as stream:
        for entry in indexed['entries']:
            stream.seek(entry['offset'])
            if stream.read(entry['size']) != files[entry['path']]:
                raise ValueError('V0.2.4 pack round-trip failed')
    report = {
        'artifact': OUTPUT_NAME,
        'stage': 'V0.2.4 opening-fix build; runtime untested; not deployed',
        'sha256': hashlib.sha256(output.read_bytes()).hexdigest(),
        'bytes': output.stat().st_size,
        'virtual_paths': sorted(files),
        'baseline': 'V0.2',
        'baseline_sha256':
            '5f41d3cc8596fd9cbb69333b36ed57b6176393276597e7b3cb48dac341be73b9',
        'preserved_v023_sha256':
            '7b2a6913d9df86757d1da57d8dc0df8635ddc6525296c59ee3cf4dd79fd85e32',
        'fixes': {
            'retinue_attachment_verification':
                'force_cqi_or_retinue_scan_or_guarded_embedded_state',
            'null_interface_owning_military_force_call':
                'removed; commanded_military_force_retinue/owning_military_force not used',
            'duplicate_opening_config_keys':
                'single_clean_opening_table_with_guard_and_force_fields',
        },
        'included_modules': [name for name, _ in MODULES],
        'included_bootstraps': [
            'bootstrap_v024_opening.lua',
            'bootstrap_v022_mercenary.lua',
            'bootstrap_v023_momentum.lua',
            'bootstrap_mvp.lua',
        ],
        'mercenary_integration':
            'existing V0.2.2 modules/bootstrap included; runtime unverified',
        'momentum': 'underlying saved-state system included; no custom UI',
        'deferred': [
            'gao_gan_mechanic_suppression',
            'advanced_court_cleanup',
            'momentum_custom_ui',
        ],
        'runtime_tested': False,
        'deployed': False,
        'dlc_ownership_bypassed': False,
    }
    (dist / 'mvp-v024-build.json').write_text(
        json.dumps(report, indent=2), encoding='utf-8')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
