-- V0.2.4 opening-fix configuration. Keeps ONE clean opening table so the
-- guard fields and the force-creation fields are both present.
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
        state = {group='fgll_190_v024', key='state', version=1},
        timing = {
            bootstrap_delay=0.5, incident_delay=0.2, verify_delay=0.5,
            load_verify_delay=0.2, host_transition_delay=0.2, opening_delay=0.8,
            mercenary_delay=0.8, momentum_delay=0.5,
        },
        host_transition = {
            enabled=true, recipient='3k_main_faction_yuan_shao',
            state_group='fgll_v024_host', state_key='prepared',
        },
        opening = {
            state_group='fgll_v024_opening', state_key='complete',
            treasury_target=5000, treasury_grant_once=5000, min_units=12,
            unit_list='3k_main_unit_metal_jian_swordguards,3k_main_unit_metal_sabre_infantry,3k_main_unit_metal_sabre_infantry,3k_main_unit_metal_sabre_infantry,3k_main_unit_wood_ji_infantry,3k_main_unit_wood_ji_infantry,3k_main_unit_wood_spear_guards,3k_main_unit_wood_spear_guards,3k_main_unit_water_archers,3k_main_unit_water_archers,3k_main_unit_fire_lance_cavalry,3k_main_unit_fire_lance_cavalry,3k_main_unit_earth_sabre_cavalry,3k_main_unit_earth_sabre_cavalry',
            require_zero_regions=true, min_forces=1,
            require_at_war_with_enemy=true, guard_min_units=3, force_creation=true,
        },
        mercenary = {
            state_group='fgll_v024_contracts', state_key='contracts',
            employers={
                '3k_main_faction_yuan_shao','3k_main_faction_cao_cao',
                '3k_main_faction_liu_bei','3k_main_faction_sun_jian',
            },
            treaty_components='treaty_components_mercenary_contract,treaty_components_mercenary_contract_proposer_declares_war_against_target,treaty_components_mercenary_contract_recipient_declares_war_against_target,treaty_components_mercenary_counter_contract_proposer_declares_war_against_target,treaty_components_mercenary_counter_contract_recipient_declares_war_against_target,treaty_components_military_access',
        },
        momentum = {
            state_group='fgll_v024_momentum', state_key='state',
            minimum=0, maximum=100, inactivity_after=3, inactivity_loss=2,
            thresholds={{at=25,key='steadfast'},{at=50,key='renowned'},{at=75,key='legendary'}},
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
        },
    },
}
