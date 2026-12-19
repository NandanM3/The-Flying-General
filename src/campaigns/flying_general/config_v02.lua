-- V0.2 host configuration. The player selects Gao Gan from 190 Expanded's
-- existing campaign menu; this does not add a faction or modify frontend DB.
return {
    namespace = 'fgll',
    campaign = '3k_main_campaign_map',
    faction = '3k_main_faction_gao_gan',
    enemy = '3k_main_faction_dong_zhuo',
    characters = {
        {role = 'leader', template = '3k_main_template_historical_lu_bu_hero_fire'},
        {role = 'companion', template = '3k_main_template_historical_lady_diao_chan_hero_water'},
        {role = 'lieutenant', template = '3k_main_template_historical_gao_shun_hero_fire'},
    },
    observed_regionless_bundle = '3k_dlc04_effect_bundle_free_force',
    mvp = {
        state = {
            group = 'fgll_190_v02',
            key = 'state',
            version = 1,
        },
        timing = {
            bootstrap_delay = 0.5,
            incident_delay = 0.2,
            verify_delay = 0.5,
            load_verify_delay = 0.2,
            host_transition_delay = 0.2,
        },
        host_transition = {
            enabled = true,
            recipient = '3k_main_faction_yuan_shao',
            state_group = 'fgll_v02_host',
            state_key = 'prepared',
        },
        diaochan = {
            incident = '3k_main_historical_dong_chain_plot_npc_01_incident',
        },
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
                bootstrap_required = true,
            },
            {
                role = 'lieutenant',
                template = '3k_main_template_historical_gao_shun_hero_fire',
                subtype = '3k_general_fire',
                allow_create = true,
                bootstrap_required = true,
                require_force = true,
            },
        },
        diplomacy = {
            independence_deal = 'data_defined_situation_vassal_declares_independence',
            independence_target = '3k_main_faction_yuan_shao',
        },
        survival = {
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
