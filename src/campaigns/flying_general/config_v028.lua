-- V0.2.8 "sword for hire": playable compromise accepted by the user
-- (docs/NEXT_INCREMENT.md). The settlement is kept and Lu Bu is deployed
-- manually by the player. Opening stages reuse the V0.2.7 adapter, minus the
-- landless gift and the automatic Lu Bu army join:
--   independence -> war_with_enemy -> anchor_army (read-only) -> lu_bu_leader
--   -> gao_shun (move + optional retinue join) -> diaochan -> funds
-- Then, every host turn: Diaochan retention, employer facts, contract
-- reconcile + stipend (once per turn, ledger-first), bounded temporary
-- support while unemployed, one dilemma prompt at most, status bundle and an
-- ECONOMY line. Player-facing dilemmas/incidents/bundles exist only when the
-- builder packed their records (fgll_records.packed); otherwise the loop logs
-- what it would offer and pays support only.
-- All amounts are provisional (see docs/MERCENARY_PLAN.md, "V0.2.8 balance").
local employers = {
    -- key = faction key (checked against the installed factions table by the
    -- builder and at runtime); id = short id used in record keys; name = text.
    {key='3k_main_faction_cao_cao', id='cao_cao', name='Cao Cao', stipend=1500},
    {key='3k_main_faction_liu_bei', id='liu_bei', name='Liu Bei', stipend=1500},
    {key='3k_main_faction_sun_jian', id='sun_jian', name='Sun Jian', stipend=1500},
    {key='3k_main_faction_yuan_shao', id='yuan_shao', name='Yuan Shao', stipend=1500},
}

return {
    namespace = 'fgll', campaign = '3k_main_campaign_map',
    faction = '3k_main_faction_gao_gan', enemy = '3k_main_faction_dong_zhuo',
    version_label = 'V0.2.8',
    mvp = {
        timing = {
            host_transition_delay=0.2,
            -- Single read-only check of Gao Shun's retinue join.
            deploy_check_delay=2.0,
            -- Turn loop runs after the opening on turn 1 and after 190E turn-start work.
            turn_delay=0.6,
            incident_delay=0.5,
        },
        diagnostics = {economy_every_turn_until=30, economy_every_n_turns=5,
                       max_army_lines=6, max_court_lines=30, court_turns={1, 2}},
        host_transition = {enabled=true, recipient='3k_main_faction_yuan_shao'},
        opening = {
            state_group='fgll_v028_opening', state_key='complete',
            attempt_key='attempted',
            treasury_target=5000, treasury_grant_once=5000,
            guard_min_units=3,
            max_retinues_per_force=3,
            retinue_units_at_max_health=true,
            -- V0.2.7 accepted compromise: no landless gift, no automatic Lu Bu join.
            landless=false, lu_bu_auto_join=false,
        },
        characters = {
            {role='leader', probe='lu_bu', template='3k_main_template_historical_lu_bu_hero_fire',
             subtype='3k_general_fire', allow_create=false, required=true, protected=true},
            {role='lieutenant', probe='gao_shun', template='3k_main_template_historical_gao_shun_hero_fire',
             subtype='3k_general_fire', allow_create=false, required=false, protected=true},
            -- Created only if no instance was ever created; never resurrected; moved
            -- if one living instance exists elsewhere; duplicates block.
            {role='companion', probe='diaochan', template='3k_main_template_historical_lady_diao_chan_hero_water',
             subtype='3k_general_water', allow_create=true, required=false, protected=true},
        },
        diaochan = {
            -- 190E MTU moves Diaochan to Dong Zhuo when this incident fires
            -- (references/VERIFIED_API.md); we move her back only if she had joined us.
            retain_incident='3k_main_historical_dong_chain_plot_npc_01_incident',
            retain_from_factions={'3k_main_faction_dong_zhuo'},
        },
        diplomacy = {
            independence_deal='data_defined_situation_vassal_declares_independence',
            independence_target='3k_main_faction_yuan_shao',
        },
        survival = {regionless_bundle='3k_dlc04_effect_bundle_free_force', duration=-1},
        employment = {
            state_group='fgll_v028_employment', state_key='state',
            employers=employers,
            enemy='3k_main_faction_dong_zhuo',
            -- Offers start on this turn (turn 1 shows the opening story only).
            first_offer_turn=2,
            -- While employed: "keep serving?" every review_interval turns and a
            -- rival bid every rival_interval turns (accepting it switches employer).
            review_interval=5, rival_interval=4,
            decline_cooldown=3, rehire_cooldown=8,
            pending_expiry_turns=1,
            -- Temporary support, separate from employer pay: only while unemployed,
            -- at most max_turns turns and max_total gold, ends at the first contract.
            support={amount=700, max_turns=5, max_total=3500, start_turn=2},
            -- DilemmaChoiceMadeEvent:choice() -> choice key. 0-based: base scripts
            -- test choice() == 0 for the first choice (docs/diagnostics/
            -- 2026-12-19-v028-evidence/call_shapes.txt, context_choice).
            choice_index={[0]='FIRST', [1]='SECOND'},
            -- Not implemented (documentation or DB evidence missing); never promised in text.
            pending_benefits={'military_access', 'protection', 'recruitment', 'replenishment', 'patron_pays'},
        },
        records = {
            -- Keys of the player-facing records generated by tools/records_v028.py.
            offer_prefix='fgll_v028_offer_', review='fgll_v028_oath',
            status_unemployed='fgll_v028_status_unemployed', status_prefix='fgll_v028_status_serving_',
            story={
                spear='fgll_v028_story_spear', red_hare_prefix='fgll_v028_story_red_hare_',
                silver='fgll_v028_story_silver', letter='fgll_v028_story_letter',
                contract_ended='fgll_v028_notice_contract_ended',
            },
        },
    },
}
