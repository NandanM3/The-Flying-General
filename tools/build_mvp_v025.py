"""Assemble the V0.2.5 opening diagnostic script; V0.2.4 sources stay untouched.

V0.2.5 = V0.2.4 opening order + polled force confirmation + read-only
PROBE/CAPABILITY/TREASURY log lines. Mercenary and Momentum bootstraps are
intentionally left out so they cannot confound the opening test; their
source modules remain in the repository for later milestones.
"""
from build_probe import ROOT

SCRIPT_PATH = 'script/campaign/mod/zzzz_fgll_190_v025.lua'
VERSION_LABEL = 'V0.2.5'
MODULES = [
    ('fgll_config', 'campaigns/flying_general/config_v025.lua'),
    ('fgll_state', 'core/state.lua'),
    ('fgll_character_guard', 'systems/character_guard.lua'),
    ('fgll_diplomacy_reconcile', 'systems/diplomacy_reconcile.lua'),
    ('fgll_landless_survival', 'systems/landless_survival.lua'),
    ('fgll_start_guard', 'systems/start_guard.lua'),
    ('fgll_opening_sequence', 'systems/opening_sequence.lua'),
    ('fgll_mvp_adapter', 'adapters/three_kingdoms_mvp.lua'),
    ('fgll_opening_adapter', 'adapters/three_kingdoms_opening_v025.lua'),
]
BOOTSTRAPS = [
    'bootstrap_v025_opening.lua',
    'bootstrap_mvp.lua',
]


def build_script_v025():
    chunks = ['-- Flying General V0.2.5 opening diagnostic build (runtime untested).\n']
    for name, relative in MODULES:
        source = (ROOT / 'src' / relative).read_text(encoding='utf-8')
        chunks.append(f'local {name} = (function()\n{source}\nend)()\n')
    for bootstrap in BOOTSTRAPS:
        chunks.append((ROOT / 'src' / bootstrap).read_text(encoding='utf-8'))
    script = '\n'.join(chunks)
    script = script.replace('[FGLL 190 MVP]', '[FGLL 190 V025]')
    script = script.replace('fgll_190_retain_companion', 'fgll_v025_retain_companion')
    script = script.replace('fgll_190_bootstrap_turn_start',
                            'fgll_v025_bootstrap_turn_start')
    return script.encode('utf-8')
