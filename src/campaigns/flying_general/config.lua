return {
    namespace = 'fgll',
    campaign = '3k_main_campaign_map',
    faction = '3k_main_faction_lu_bu',
    enemy = '3k_main_faction_dong_zhuo',
    characters = {
        {role = 'leader', template = '3k_main_template_historical_lu_bu_hero_fire'},
        {role = 'companion', template = '3k_main_template_historical_lady_diao_chan_hero_water'},
        {role = 'lieutenant', template = '3k_main_template_historical_zhang_liao_hero_metal'},
    },
    -- Observation only: the existing mod owns this bundle; we never alter it.
    observed_regionless_bundle = '3k_dlc04_effect_bundle_free_force',
    -- Layered V0.1 add-on data. All faction, character and deal keys live here.
    mvp = {
        state = {
            group = 'fgll_190_mvp',
            key = 'state',
            version = 1,
        },
        timing = {
            bootstrap_delay = 0.5,
            incident_delay = 0.2,
            verify_delay = 0.5,
            load_verify_delay = 0.2,
        },
        diaochan = {
            incident = '3k_main_historical_dong_chain_plot_npc_01_incident',
        },
        -- Checked across every court so a duplicate is never accepted or created.
        characters = {
            {
                role = 'leader',
                template = '3k_main_template_historical_lu_bu_hero_fire',
                bootstrap_required = true,
                require_leader = true,
            },
            {
                role = 'companion',
                template = '3k_main_template_historical_lady_diao_chan_hero_water',
                subtype = '3k_general_water',
                allow_create = true,
                bootstrap_required = false,
            },
            {
                role = 'lieutenant',
                template = '3k_main_template_historical_gao_shun_hero_fire',
                bootstrap_required = true,
                require_force = true,
            },
        },
        diplomacy = {
            -- Primary faction is the vassal, target is the old master. Native
            -- DLC05 global events use this same deal and orientation.
            independence_deal = 'data_defined_situation_vassal_declares_independence',
        },
        survival = {
            -- 190E's regionless.lua owns the global zero-region listener and applies
            -- this bundle to every settlement-free faction at turn start/end. We do
            -- not replace that listener; we only make sure the same bundle is active
            -- for Lu Bu when the layered opening completes (and verify it read-only).
            regionless_bundle = '3k_dlc04_effect_bundle_free_force',
            duration = -1,
            apply_if_missing_at_start = true,
            require_at_start = true,
        },
        opening = {
            require_zero_regions = true,
            min_forces = 1,
            require_at_war_with_enemy = true,
        },
    },
}
