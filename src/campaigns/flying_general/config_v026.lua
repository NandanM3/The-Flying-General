-- V0.2.6 opening candidate. V0.2.5 order, polling window and diagnostics,
-- with Lu Bu's army created by the documented 3K
-- MODIFY_CHARACTER:create_force(region, units, x, y, id, health, orientation)
-- instead of the legacy cm:create_force_with_existing_general wrapper, which
-- V0.2.5 runtime evidence showed silently creating nothing. The unit list is
-- one retinue (a 3K general leads at most six units). Landless start is kept:
-- settlements go to Yuan Shao only after the army and companions are confirmed.
-- State groups are versioned so an older save is never mistaken for V0.2.6.
return {
    namespace = 'fgll', campaign = '3k_main_campaign_map',
    faction = '3k_main_faction_gao_gan', enemy = '3k_main_faction_dong_zhuo',
    characters = {
        {role='leader', template='3k_main_template_historical_lu_bu_hero_fire'},
        {role='companion', template='3k_main_template_historical_lady_diao_chan_hero_water'},
        {role='lieutenant', template='3k_main_template_historical_gao_shun_hero_fire'},
    },
    observed_regionless_bundle = '3k_dlc04_effect_bundle_free_force',
    mvp = {
        state = {group='fgll_190_v026', key='state', version=1},
        timing = {
            -- Shared bootstrap/verification runs only after the host opening
            -- has had its full force-polling window (0.2 + 8 * 0.5 = 4.2s).
            bootstrap_delay=6.0, incident_delay=0.2, verify_delay=0.5,
            load_verify_delay=0.2, host_transition_delay=0.2,
            force_poll_delay=0.5, force_poll_attempts=8,
        },
        diagnostics = {treasury_turns=4},
        host_transition = {
            enabled=true, recipient='3k_main_faction_yuan_shao',
            state_group='fgll_v026_host', state_key='prepared',
        },
        opening = {
            state_group='fgll_v026_opening', state_key='complete',
            treasury_target=5000, treasury_grant_once=5000,
            -- One retinue: Lu Bu's own six units. Diaochan and Gao Shun join
            -- as further retinue generals via add_existing_character_as_retinue.
            min_units=6, max_units_per_retinue=6,
            unit_list='3k_main_unit_fire_lance_cavalry,3k_main_unit_fire_lance_cavalry,3k_main_unit_earth_sabre_cavalry,3k_main_unit_metal_sabre_infantry,3k_main_unit_wood_spear_guards,3k_main_unit_water_archers',
            -- MODIFY_CHARACTER:create_force trailing arguments (3K reference).
            -- The id is echoed by ScriptedForceCreated; health is a percentage.
            force_id='fgll_v026_lu_bu_force', force_health_percentage=100,
            require_zero_regions=true, min_forces=1,
            require_at_war_with_enemy=true, guard_min_units=3, force_creation=true,
        },
        diaochan = {incident='3k_main_historical_dong_chain_plot_npc_01_incident'},
        characters = {
            {role='leader', template='3k_main_template_historical_lu_bu_hero_fire', bootstrap_required=true, require_leader=true, require_force=true, subtype='3k_general_fire', allow_create=true},
            {role='companion', template='3k_main_template_historical_lady_diao_chan_hero_water', subtype='3k_general_water', allow_create=true, bootstrap_required=true, require_force=true},
            {role='lieutenant', template='3k_main_template_historical_gao_shun_hero_fire', subtype='3k_general_fire', allow_create=true, bootstrap_required=true, require_force=true},
        },
        diplomacy = {
            independence_deal='data_defined_situation_vassal_declares_independence',
            independence_target='3k_main_faction_yuan_shao',
        },
        survival = {
            regionless_bundle='3k_dlc04_effect_bundle_free_force',
            duration=-1, apply_if_missing_at_start=true, require_at_start=true,
        },
        deferred = {
            gao_gan_mechanic_suppression=true,
            advanced_court_cleanup=true,
            momentum_custom_ui=true,
            mercenary_bootstrap=true,
            momentum_bootstrap=true,
        },
    },
}
