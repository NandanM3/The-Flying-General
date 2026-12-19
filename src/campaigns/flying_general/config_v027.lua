-- V0.2.7 staged opening: independence first, then keep an existing army.
-- V0.2.6 runtime evidence (docs/diagnostics/2026-12-19-v026-*): the documented
-- MODIFY_CHARACTER:default_force_orientation_angle is nil in this engine, so
-- no army is created in V0.2.7. Stages run in this order and report separately:
--   1 independence from Yuan Shao (no character or army involved)
--   2 war with Dong Zhuo (kept or declared)
--   3 anchor army: an existing living Gao Gan army, read-only selection
--   4 Lu Bu moved in and made leader (runtime-verified in V0.2.5/V0.2.6)
--   5 Lu Bu (and optionally Gao Shun) joined to the anchor army as retinue
--     generals via MODIFY_MILITARY_FORCE:add_existing_character_as_retinue
--   6 opening funds
--   7 landless start, only when independence, the anchor army and Lu Bu's
--     place in it are all confirmed and the recipient is at peace with the host.
-- Diaochan, court cleanup, mercenary contracts and Momentum stay deferred.
-- State groups are versioned so an older save is never mistaken for V0.2.7.
return {
    namespace = 'fgll', campaign = '3k_main_campaign_map',
    faction = '3k_main_faction_gao_gan', enemy = '3k_main_faction_dong_zhuo',
    mvp = {
        timing = {
            host_transition_delay=0.2,
            -- Bounded read-only wait for the retinue attachment to show up.
            deploy_poll_delay=0.5, deploy_poll_attempts=8,
        },
        diagnostics = {treasury_turns=4, max_army_lines=6},
        host_transition = {
            enabled=true, recipient='3k_main_faction_yuan_shao',
        },
        opening = {
            state_group='fgll_v027_opening', state_key='complete',
            attempt_key='attempted',
            treasury_target=5000, treasury_grant_once=5000,
            -- Anchor army: an existing host army with a general and units.
            guard_min_units=3,
            -- Public 3K rule: an army holds up to three retinues.
            max_retinues_per_force=3,
            -- MODIFY_MILITARY_FORCE:add_existing_character_as_retinue's
            -- second argument (create_units_at_max_health) per the 3K reference.
            retinue_units_at_max_health=true,
            require_zero_regions=true,
        },
        characters = {
            {role='leader', probe='lu_bu', template='3k_main_template_historical_lu_bu_hero_fire',
             subtype='3k_general_fire', allow_create=false, required=true},
            -- Optional this increment: reported, never blocks other stages.
            {role='lieutenant', probe='gao_shun', template='3k_main_template_historical_gao_shun_hero_fire',
             subtype='3k_general_fire', allow_create=false, required=false},
        },
        diplomacy = {
            independence_deal='data_defined_situation_vassal_declares_independence',
            independence_target='3k_main_faction_yuan_shao',
        },
        survival = {
            regionless_bundle='3k_dlc04_effect_bundle_free_force', duration=-1,
        },
        -- Read-only evidence for the mercenary plan (docs/MERCENARY_PLAN.md):
        -- one PATRON line per candidate after the opening. Nothing is offered.
        patron_probe = {
            candidates={'3k_main_faction_yuan_shao', '3k_main_faction_cao_cao',
                        '3k_main_faction_liu_bei', '3k_main_faction_sun_jian'},
            access_deal='data_defined_situation_military_access',
            access_component='treaty_components_military_access',
        },
        deferred = {
            diaochan=true, advanced_court_cleanup=true,
            gao_gan_mechanic_suppression=true, army_creation=true,
            mercenary_bootstrap=true, momentum_bootstrap=true,
        },
    },
}
