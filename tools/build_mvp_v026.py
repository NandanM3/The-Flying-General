"""Assemble the V0.2.6 opening candidate; V0.2.4/V0.2.5 sources stay untouched.

V0.2.6 = V0.2.5 opening order and diagnostics, with Lu Bu's army created by
the documented 3K MODIFY_CHARACTER:create_force call (the legacy
cm:create_force_with_existing_general wrapper is no longer used) and a
single-retinue unit list of at most six units. Mercenary and Momentum
bootstraps remain out of the pack until the opening passes.
"""
from build_probe import ROOT

SCRIPT_PATH = 'script/campaign/mod/zzzz_fgll_190_v026.lua'
VERSION_LABEL = 'V0.2.6'
MODULES = [
    ('fgll_config', 'campaigns/flying_general/config_v026.lua'),
    ('fgll_state', 'core/state.lua'),
    ('fgll_character_guard', 'systems/character_guard.lua'),
    ('fgll_diplomacy_reconcile', 'systems/diplomacy_reconcile.lua'),
    ('fgll_landless_survival', 'systems/landless_survival.lua'),
    ('fgll_start_guard', 'systems/start_guard.lua'),
    ('fgll_opening_sequence', 'systems/opening_sequence.lua'),
    ('fgll_mvp_adapter', 'adapters/three_kingdoms_mvp.lua'),
    ('fgll_opening_adapter', 'adapters/three_kingdoms_opening_v026.lua'),
]
BOOTSTRAPS = [
    'bootstrap_v026_opening.lua',
    'bootstrap_mvp.lua',
]


def build_script_v026():
    chunks = ['-- Flying General V0.2.6 opening candidate (runtime untested).\n']
    for name, relative in MODULES:
        source = (ROOT / 'src' / relative).read_text(encoding='utf-8')
        chunks.append(f'local {name} = (function()\n{source}\nend)()\n')
    for bootstrap in BOOTSTRAPS:
        chunks.append((ROOT / 'src' / bootstrap).read_text(encoding='utf-8'))
    script = '\n'.join(chunks)
    script = script.replace('[FGLL 190 MVP]', '[FGLL 190 V026]')
    script = script.replace('fgll_190_retain_companion', 'fgll_v026_retain_companion')
    script = script.replace('fgll_190_bootstrap_turn_start',
                            'fgll_v026_bootstrap_turn_start')
    return script.encode('utf-8')
