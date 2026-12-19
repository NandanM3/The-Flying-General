"""Assemble the V0.2.7 staged-opening candidate; earlier sources stay untouched.

V0.2.7 = independence first (no character or army involved), keep an
existing Gao Gan army, move Lu Bu in as leader and join him to that army as
a retinue general, then a landless start only when all of that is confirmed.
No army is created. The shared V0.2.x bootstrap (bootstrap_mvp.lua) is not
packaged: its preflight assumes Lu Bu commands his own army, which V0.2.7
no longer requires. Mercenary and Momentum bootstraps remain out of the pack.
"""
from build_probe import ROOT

SCRIPT_PATH = 'script/campaign/mod/zzzz_fgll_190_v027.lua'
VERSION_LABEL = 'V0.2.7'
MODULES = [
    ('fgll_config', 'campaigns/flying_general/config_v027.lua'),
    ('fgll_character_guard', 'systems/character_guard.lua'),
    ('fgll_mvp_adapter', 'adapters/three_kingdoms_mvp.lua'),
    ('fgll_opening_adapter', 'adapters/three_kingdoms_opening_v027.lua'),
]
BOOTSTRAPS = [
    'bootstrap_v027_opening.lua',
]


def build_script_v027():
    chunks = ['-- Flying General V0.2.7 staged opening candidate (runtime untested).\n']
    for name, relative in MODULES:
        source = (ROOT / 'src' / relative).read_text(encoding='utf-8')
        chunks.append(f'local {name} = (function()\n{source}\nend)()\n')
    for bootstrap in BOOTSTRAPS:
        chunks.append((ROOT / 'src' / bootstrap).read_text(encoding='utf-8'))
    return '\n'.join(chunks).encode('utf-8')
