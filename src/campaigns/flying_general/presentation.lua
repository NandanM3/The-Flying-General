-- Presentation metadata only. Keys/assets are unresolved until linked in a
-- campaign frontend or localization record. No DB or startpos files are emitted.
return {
    namespace='fgll',
    name_key='fgll_faction_flying_general_name',
    description_key='fgll_faction_flying_general_description',
    objective_keys={
        'fgll_objective_opening_find_patron',
        'fgll_objective_opening_survive_landless',
        'fgll_objective_opening_complete_contract',
    },
    tooltip_keys={
        momentum='fgll_tooltip_momentum',
        contracts='fgll_tooltip_mercenary_contracts',
        patronage='fgll_tooltip_patronage',
    },
    -- Prefer existing 190E/Gao Gan/Lu Bu visual assets; no custom art is authored here.
    existing_asset_candidates={
        banner='existing_faction_banner_asset_not_selected',
        colour='existing_human_faction_colour_not_selected',
    },
}
