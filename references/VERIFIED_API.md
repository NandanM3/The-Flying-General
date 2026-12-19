# Verified API and data reference (static inspection only)

All items below were observed in base-game scripts, installed 190 Expanded scripts or decoded DB rows. None has been runtime-verified in a launched game. Do not invent calls not listed here without checking the referenced source.

## Campaign and Lua environment

- Campaign guard: `cm:query_model():campaign_name() == "3k_main_campaign_map"`; single-player check `cm:is_multiplayer() == false`; local player `cm:get_local_faction(true)`.
- First-tick registration: `cm:add_first_tick_callback(function() ... end)` (190E `mtu_campaign_global_events.lua` tail, probe).
- Delayed callbacks: `cm:callback(function() ... end, seconds)` (190E `ironic_events.lua` `lu_bu_helper` uses 0.1, 0.2, 0.3, 0.4).
- Listeners: `core:add_listener(unique_name, "FactionTurnStart"|"IncidentOccuredEvent", condition, callback, false)`. Event context has `context:query_model():turn_number()`, `context:faction():name()`, `context:faction():is_human()`, `context:incident()`. MTU incident listener uses `IncidentOccuredEvent` + `context:incident() == "3k_main_historical_dong_chain_plot_npc_01_incident"`.
- Saved values (verified in 190E `horde_mechanic.lua:175-176,2399-2400,2568` and `ironic_bq_mute.lua:168-169,266`): container group is the LAST argument. `cm:saved_value_exists(key, group)`, `cm:get_saved_value(key, group)`, `cm:set_saved_value(key, value, group)`. 2-argument primitives omit group: `cm:set_saved_value(key, value)` / `cm:get_saved_value(key)` / `cm:saved_value_exists(key)`. `get_saved_value` raises if missing, so guard with `saved_value_exists`. A throw inside a callback can lose pending saved-value blob changes (comments in `ironic_stables.lua`); wrap callbacks in `pcall`. Our state uses key `state`, group `fgll_190_mvp`.
- Logging: global `ModLog(string)` (190E `ironic_events.lua`); fallback `out(string)`.

## Factions, characters, diplomacy

- Faction query: `cm:query_faction(key)`; `:is_null_interface()`, `:is_dead()`, `:is_human()`, `:name()`, `:region_list():num_items()`, `:military_force_list():num_items()`, `:character_list()`, `:faction_leader()`, `:has_specified_diplomatic_deal_with(deal_key, target_faction)`.
- World scan: `cm:query_model():world():faction_list()` then `faction:character_list()` (190E `ironic_events.lua` `lu_bu_helper`).
- Character query: `cqi()`, `is_null_interface()`, `is_dead()`, `generation_template_key()`, `faction():name()`, `has_military_force()`, `military_force()`, `is_faction_leader()`; force `command_queue_index()` for an id.
- Single template lookup: `cm:query_model():character_for_template(template_key)` (MTU `character_join`); nil/null means not created, existing dead checked with `is_dead()`.
- Identity state: `cm:modify_character(query_character)` (MTU) then `:set_is_deployable(true)` and `:move_to_faction_and_make_recruited(faction_key)` (MTU `character_join`; base scripts also pass cqi directly).
- Create character: `cm:modify_faction(faction_key):create_character_from_template("general", subtype_key, template_key, true)` (MTU `character_join`, 190E `lib_ironicscriptdata.lua`).
- Vassal query: `diplomacy_manager:get_vassal_master(faction_key)` returns master query faction or nil (base `3k_campaign_diplomacy_manager.lua:393`, nil-guarded in 190E `ironic_events.lua`).
- War query: `diplomacy_manager:is_at_war_with(faction_a, faction_b)` (base manager).
- Automatic deal (base manager `:552`): `diplomacy_manager:apply_automatic_deal_between_factions(primary_faction_key, target_faction_key, deal_key, is_silent)`; validates and calls `cm:modify_faction(primary):apply_automatic_diplomatic_deal(deal_key, target_query_faction, "faction_key:"..target_key)`. Returns false if rejected. Base `resource_qupan.lua:380` uses it without a `deal_cqi` for generic break deals.
- Force war (base manager `:614`): `diplomacy_manager:force_declare_war(faction_key, target_faction_key, is_silent)` rejects self/already-at-war, then applies `data_defined_situation_war_proposer_to_recipient`.
- Vassal independence: DLC05 `dlc05_campaign_global_events.lua:429-432` calls `apply_automatic_deal_between_factions(vassal, master, "data_defined_situation_vassal_declares_independence")` (Sun Ce/Wu Jing vs Yuan Shu). DB maps it to deal `3k_dlc05_automatic_deal_declare_independence` -> component `treaty_components_declare_independence`; replacement table breaks `vassalage_recipient_to_proposer`. Generic break-deal with a cqi: mercenary treaties `break_treaty` uses `modifed_faction:apply_automatic_diplomatic_deal("data_defined_situation_break_deal", cm:query_faction(recipient), "deal_cqi:"..cqi)`.

## Runtime observations (V0.2.5, 2026-12-19, docs/diagnostics/2026-12-19-v025-*)

First engine evidence in this project; one new 190 Gao Gan campaign, candidate SHA-256 `f33d15bf…f971`.
- Works: `cm:modify_character(cqi)` → `move_to_faction_and_make_recruited(host)`, `set_is_deployable(true)`, `replenish_action_points()`, `assign_faction_leader()` (Lü Bu became host leader); `query_faction:get_valid_spawn_location_in_region(region, false)` returned a position; `diplomacy_manager:get_vassal_master` / `is_at_war_with`; `FactionTurnStart` + `cm:callback`; `query_faction:treasury()`.
- At the 190 start Lü Bu (CQI varies) is in **Dong Zhuo's** faction commanding a force. After `move_to_faction_and_make_recruited` he has no force (court, UI cooldown).
- `cm:create_force_with_existing_general(<bare cqi>, faction, units, region, x, y, 'new_general', nil, 100)` raised nothing and created nothing within 4 s. Not a valid 3K army-creation path for this project.

## Runtime observations (V0.2.6, 2026-12-19, docs/diagnostics/2026-12-19-v026-*)

Installed SHA-256 `3c728abe…9d65`, built from bd04e5b; one new 190 Gao Gan campaign.
- `cm:modify_character(cqi).create_force` is a function, but `cm:modify_character(cqi).default_force_orientation_angle` is **nil** although the 3K reference documents it. Calling it raised `attempt to call method 'default_force_orientation_angle' (a nil value)`; `create_force` itself was never reached. Documented ≠ present: look methods up before calling.
- `global.spawn_character_create_army` is a function (190E helper reachable from our script; signature/definition not yet read).
- Before the move Lü Bu (Dong Zhuo) reports `has_force=true deployable=true is_deployed=false`; after `move_to_faction_and_make_recruited` + `assign_faction_leader` he is Gao Gan's leader with `has_force=false deployable=true is_deployed=false`.
- Gao Gan start state: treasury 3000, regions 1, forces 2, vassal master Yuan Shao, already at war with Dong Zhuo, Yuan Shao not at war with Gao Gan.

## User-reported results (V0.2.7, 2026-12-19, docs/NEXT_INCREMENT.md; manual observations, no log lines)

Installed SHA-256 `6443c8a3…6bb6`.
- `diplomacy_manager:apply_automatic_deal_between_factions(host, Yuan Shao, data_defined_situation_vassal_declares_independence, true)` ended the vassalage and left Gao Gan at war with Yuan Shao.
- `MODIFY_FACTION:increase_treasury(5000)` worked (3000 → 8000).
- `MODIFY_MILITARY_FORCE:add_existing_character_as_retinue(cm:modify_character(lu_bu_cqi), true)` did not place Lü Bu (leader, one-turn cooldown) in the retained army. Gao Shun is in that army (whether he joined through the call or was already there is not logged).

## Gaming-PC static evidence, V0.2.8 run 1 (2026-12-19, docs/diagnostics/2026-12-19-v028-evidence; read-only, no game launch)

- Installed versions: dilemmas v1 (has `icon_override`), cdir_events_dilemma_choice_details v2, dilemma option junctions v0 (has `target`), dilemma payloads v0 (has `target_key`), incidents v1 (has `should_apply_payloads`), incident option junctions v0, incident payloads v0, effect_bundles v3, factions v41 (all four employers present), unit_abilities v18, unit_special_abilities v49, ability-to-phase junctions v1, special_ability_phases v32, phase stat effects v3, phase attribute effects v1, battle_vortexs v15, projectiles v46, land_units_to_unit_abilites_junctions v0, effect_bonus_value_unit_ability_junctions v0.
- Loc: 190E files are `FF FE LOC 00`, version 1, 0 decode errors. The base `local_en.pack` was not among the scanned packs.
- Call shapes in base scripts (static): `cm:modify_faction(key):trigger_dilemma(key, true)` and `:trigger_incident(key, true)` return a boolean; `cm:trigger_dilemma(faction, key, true)` also exists. `context:choice()` is 0-based (first choice = 0). `event_gen:dilemma_choice_made(query_faction, key)` returns a number. `projected_net_income()` is used by base and 190E (190E comments it as the UI's predicted net income). No `:upkeep(` call found. `decrease_treasury`, `apply_effect_bundle(key, -1)` and `character_posts()` appear in installed scripts.
- Installed precedents: 538 dilemmas (293 not generated; 17 of those without payloads, 13 without option rows); incidents 775 not generated, 144 without payloads. A scripted payload-free dilemma's option rows are targeting conditions only (e.g. self/target-faction conditions, unique default). Reference bundle `3k_dlc04_effect_bundle_free_force` is faction-targeted, positive, shown in generic UI.
- `3k_main_ability_rage_of_lu_ji` (190E/MTU, "Rage of Lü Ji"): `splash_attack_damage=5000`, extra melee 45, recharge 60, active 10; its phase has `damage_amount=0`, no stat effects, enemies only; granted to generic heroes of all five elements by an MTU skill. **Not** Lü Bu's Rage; listed only as a schema example.

## 3K public interface reference (documentation, not runtime evidence)

Source: https://chadvandy.github.io/tw_modding_resources/3k/scripting_doc.html ("Three Kingdoms Events & Interfaces"). Signatures as documented; the page has gaps and inconsistent quoting.
- `create_force_with_existing_general` and `char_lookup_str` do **not** appear in the 3K reference. In WH2/Troy campaign-manager docs the wrapper takes a character *lookup string* (`"character_cqi:N"`) and an optional callback, so the V0.2.4/V0.2.5 call shape matched no documented version.
- MODIFY_CHARACTER: `create_force(region_key, unit_list, x, y, id, starting_health_percentage_override, starting_orientation_angle)` "Create an army at a position"; `default_force_orientation_angle()` → float; `set_is_deployable(bool)` "Set if the character can be deployed as a general"; `move_to_faction_and_make_recruited(faction_key)`; `assign_faction_leader()`; `teleport_to(x, y)`. No cooldown-related method exists.
- MODIFY_FACTION: `create_force(unit_list, region_key, x, y, id, exclude_named_characters, health, orientation)`; `create_force_with_general(unit_list, region_key, x, y, agent_type, agent_subtype, template_key, id, make_faction_leader, health, orientation)`; `create_character_from_template(agent_type, subtype, template, must_be_adult)`; `increase_treasury(n)` / `decrease_treasury(n)`.
- QUERY_FACTION: `get_valid_spawn_location_in_region(region_key, ignore_zoc)` → (found, x, y); `treasury()`.
- QUERY_CHARACTER: `get_is_deployable()`, `is_deployed()`. QUERY_MILITARY_FORCE: `has_general()`, `general_character()`.
- MODIFY_MILITARY_FORCE: `add_existing_character_as_retinue(modify_character, create_units_at_max_health)` "Deploys the given modifying character into the force."
- Events: `ScriptedForceCreated` (`context:id()`), `MilitaryForceCreated` (`context:military_force_created()`).
- Game rule (public sources): a 3K army is up to three retinues; one general leads at most six units.
- Exact argument types for `create_force` (e.g. health as 100 vs 1.0) still need local call-site evidence: `tools/find_call_shapes.py`.
- Added 2026-12-19 for V0.2.7 (same page; all unverified at runtime and looked up before use):
  - QUERY_FACTION: `can_apply_automatic_diplomatic_deal(automatic_deal_key, other_query_faction, parameters) -> bool` (read-only validity check); `is_vassal() -> bool`; `has_specified_diplomatic_deal_with(component_key, other_query_faction) -> bool`; `diplomatic_deal_list()`; `military_force_list()`, `region_list()`.
  - MODIFY_FACTION: `apply_automatic_diplomatic_deal(automatic_deal_key, other_query_faction, parameters)` ("cannot be rejected; it is up to you to ensure it is valid"); parameters are comma-separated `faction_key:x`, `deal_cqi:x`, `character_cqi:x`, etc.; `default_force_orientation_angle()` (also documented on MODIFY_CHARACTER, where it is nil at runtime).
  - MODIFY_MODEL: `get_modify_military_force(query_military_force)`, `get_modify_character(query_character)`, `get_modify_faction(query_faction)`, `get_modify_region(query_region)`; `enable_diplomacy/disable_diplomacy(proposer_filter, recipient_filter, component_keys, reason_key)`.
  - MODIFY_MILITARY_FORCE (full list): `add_existing_character_as_retinue(modify_character, create_units_at_max_health)`, `change_stance`, `apply_effect_bundle`, `remove_effect_bundle`, `set_retreated`, mustering, `force_immediate_construct_siege_item`. There is **no add-unit method**.
  - QUERY_MILITARY_FORCE: `character_list()` ("characters embedded in the military force"), `military_force_retinues()`, `has_general()`, `general_character()`, `unit_list()`, `is_armed_citizenry()`, `contains_mercenaries()`, `upkeep()`.
  - QUERY_CHARACTER: `has_military_force()` ("does this character command a military force?"), `military_force()`, `is_character_in_faction_recruited_characters()`, `commanded_military_force_retinue()`.
  - Added 2026-12-19 for V0.2.8 (same page; unverified at runtime, looked up before use, finder sections in docs/LOCAL_BUILD.md):
    - MODIFY_FACTION: `trigger_dilemma(dilemma_keys, fire_immediately) -> bool` ("true if a dilemma was launched"; keys comma-separated), `trigger_incident(incident_keys, fire_immediately) -> bool`, `apply_effect_bundle(key, turns)`, `remove_effect_bundle(key)`, `create_character_from_template(...)` returns an optional MODIFY_CHARACTER.
    - MODIFY_MODEL: `create_dilemma(key)` / `create_incident(key)` return a MODIFY_EVENT_BUILDER (not used).
    - Events: `DilemmaChoiceMadeEvent` (`choice()` card32, `dilemma()`, `faction()`, `modify_model()`, `query_model()`), `DilemmaIssuedEvent`, `IncidentOccuredEvent` (`incident()`, `faction()`). QUERY_EVENT_GENERATOR (`query_model():event_generator_interface()`): `dilemma_choice_made(faction, dilemma_key) -> String` ("NONE" if not made); used only as a cross-check of the choice index.
    - QUERY_FACTION: `projected_net_income()`, `losing_money()`, `character_posts()`, `upkeep_expenditure_percent()`, `has_effect_bundle(key)`. QUERY_CHARACTER: `character_post()`. QUERY_MILITARY_FORCE: `upkeep()`.
    - MODIFY_EPISODIC_SCRIPTING: `toggle_dilemma_generation` (not used). MODIFY_CHARACTER: `kill_character(bool)` (deliberately not used).
  - Not documented on that page: `campaign_manager`/`diplomacy_manager` Lua helpers (those come from base scripts, static evidence above), any character cooldown method, any independence event. Events present: `MilitaryForceRetinueCreated`, `ClanBecomesVassal`, `DiplomacyDealNegotiated`, `CharacterBecomesFactionLeader`.

## 190 Expanded integration facts

- `IronicStartingLuBuorDong` (`script/campaign/mod/ironic_events.lua` ~628): listener on `FactionTurnStart` when `context:query_model():turn_number() == 1`; for human `3k_main_faction_lu_bu`: spawns Ding Yuan (`3k_dlc04_template_historical_ding_yuan_wood`), equips/defeats CEO, kills Ding Yuan, moves Lu Ji, Lady Du, Qin Yilu, Li Su, Lady Yan, Lu Bu, Gao Shun to Lu Bu; assigns Lu Bu leader and Lu Ji `faction_heir`; calls `spawn_character_create_army("3k_main_faction_lu_bu", "3k_main_luoyang_resource_1", "3k_main_template_historical_gao_shun_hero_fire")`; adds Hou Cheng (`3k_dlc05_template_historical_hou_cheng_hero_wood`); replenishes Gao Shun AP; applies `data_defined_situation_set_up_lu_bu_annexation` to every living faction except `rebels`, self and `vassal_master`.
- `lu_bu_helper` (`ironic_events.lua` ~163) alternatively batches the same with callbacks at 0.1/0.2/0.3/0.4s (Ding Yuan, moves, leader/heir/army, annexation). Our MVP waits 0.5s after the human Lu Bu turn start before bootstrapping.
- 190E `ironic_events.lua` is loaded before our `zzzz_fgll_190_mvp.lua`; 190E's `0_ironic_subfolder_loader.lua` only loads subfolders and is left untouched.
- MTU: `mtu_global_events:initialise()` runs on first tick and registers listener `mtu_fix_vanilla_diaochan_join` for `IncidentOccuredEvent` / `3k_main_historical_dong_chain_plot_npc_01_incident`; callback calls `character_join("3k_main_faction_dong_zhuo", "3k_general_water", "3k_main_template_historical_lady_diao_chan_hero_water", true)`. `character_join(..., move=true)`: if existing alive char is not in Dong Zhuo, `set_is_deployable(true)` + `move_to_faction_and_make_recruited(Dong Zhuo)`; if missing, `create_character_from_template("general", "3k_general_water", template, false)`.
- 190E `regionless.lua`: first-tick `IronRegionLessEffectFix:initialise()` registers persistent `FactionTurnStart`/`FactionTurnEnd` listeners `RegionLessStartFaction`/`RegionLessEndFaction` returning true for every faction. If `context:faction():region_list():num_items() == 0`, applies `"3k_dlc04_effect_bundle_free_force"` with duration `-1` when `has_effect_bundle` is false; otherwise removes it when present. Uses `cm:modify_faction(context:faction()):apply_effect_bundle(...)`/`:remove_effect_bundle(...)`. Base/190E scripts also call `cm:modify_faction(faction_key_string)` (e.g. `council_fix.lua`, `horde_mechanic.lua`), matching our adapter's string-key call shape.
- 190E `horde_mechanic.lua`: large UI-driven horde system with `save_key="ironic_horde_state"`, `save_group="ironic_horde"`, faction gating for five `ironic_faction_*` factions (Wuhuan, Xiongnu, Kuitou, Tuoba, Di), many `ModelScriptNotificationEvent`/faction listeners and `horde_panel` UI. Not reused as UI for Lü Bu in V0.1; only inspected for saved-value/effect-bundle API shapes and kept unmodified.
- Survival bundle caveat: 190E `regionless_recruit` rows add a dummy recruitment tooltip and 10 foreign-land replenishment to `3k_dlc04_effect_bundle_free_force`; assembly-kit XML base bundle also contains regionless supplies/reduced upkeep. Do not claim functional recruitment from the tooltip; whether the bundle gives workable Lü Bu settlement-free survival is a runtime question.
- Native Lu Bu identity rows: template `3k_main_template_historical_lu_bu_hero_fire`; Diaochan `3k_main_template_historical_lady_diao_chan_hero_water`; Gao Shun `3k_main_template_historical_gao_shun_hero_fire`; Hou Cheng `3k_dlc05_template_historical_hou_cheng_hero_wood`; spawn region `3k_main_luoyang_resource_1`; 190E frontend leader `3k_main_political_party_lu_bu_190` is already mapped to `3k_main_faction_lu_bu` with template `3k_main_template_historical_lu_bu_hero_fire` and bundle `3k_dlc05_frontend_leader_bundle_lu_bu_ruler`.
- Vassal CEO surge in DLC05 requires `not cm:query_faction("3k_main_faction_lu_bu"):has_specified_diplomatic_deal_with_anybody("treaty_components_vassalage")`.

## Decoded DB facts

- Base `frontend_factions_tables/data__`: `3k_main_faction_lu_bu` row `active_years_start=194, active_years_end=199, sort_order=22, playstyle=3k_main_faction_lu_bu`. 190E's `gaoganresource` has 102 rows with sort orders 99..200 and no Lu Bu row.
- Startpos `start_pos_diplomacy_simple_deals_tables` (`data_3k_main_campaign_map`): `{"id":"ironic_dip_deal_start_pos_vassal_lu_bu_dong_zhuo","proposer":"2120137582","recipient":"1073678827","component":"treaty_components_start_pos_vassalise_recipient","established_how_many_turns_before_start_of_game":2}`. Startpos faction IDs: Dong Zhuo `2120137582`, Lu Bu `1073678827`.
- DB file wire format round-trips `frontend_factions_tables` v4 row: header `fd fe fc ff`, UTF-16LE GUID (u16 length + chars), `fc fd fe ff`, i32 version, u8 flag, u32 count, then each row fields in schema order (`StringU8` = u16 length + bytes; `I32` = i32 LE; bool = u8). `tools/build_mvp.py` encoder reproduces 190E's `gaoganresource` raw bytes exactly before emitting our single row.
- RPFM schema source: `references/schema_frontend_3k.ron` (frontend subset; full schema local) (commit `342e5aba0b09c0175b0c7c54ae302df97d7a86bf`, MIT).

## Base/module identifiers in use

- Namespace `fgll`; script path `script/campaign/mod/zzzz_fgll_190_mvp.lua`; DB path `db/frontend_factions_tables/fgll_lu_bu_190`.
- Saved-state group `fgll_190_mvp`, key `state`, version 1.
- Listener keys `fgll_190_retain_companion`, `fgll_190_bootstrap_turn_start`.
- Log tag `[FGLL 190 MVP]`.
- Installed 190E Epic pack SHA-256 `24DA0F58023EEFC124717C36386E54EFA7D599400EDA655E215FEF38D6D188C7` (must remain unchanged).

## Frontend investigation and V0.1.1

- Read-only launcher evidence: EOS `mods.json` and game-written `scripts/used_mods.txt` list 190 Expanded at order 0 and `fgll_190_mvp.pack` at order 1. The installed add-on SHA-256 matches V0.1.1 `512ba60e19f9dd42a4c8bc0b9ef5fac7d1825bbe2c32177f3ebe2e7199ef1ec2`, not V0.1; the 190E fingerprint is unchanged. User still reports no 190 Lu Bu entry.
- RPFM's Total War table-fragment guidance says fragments merge by key and the first matching row wins; an `@`-prefixed file is the high-priority override pattern ahead of base `data__`. This also matches 190E's `@@@ironic_changed_factions` fragments that carry changed faction keys. V0.1 used `fgll_lu_bu_190`, which sorts after `data__`, so the base 194–199 row could win despite the pack being enabled.
- 190E already has the Epic main-campaign mapping `3k_main_faction_lu_bu` → `3k_main_political_party_lu_bu_190`, plus leader/character/unique-character, playstyle and 190 relationship rows. Its `start_pos_factions` row is `playable=true` but references `3k_dlc05_initial_data_faction_lu_bu`; the 190 leader row references `3k_dlc05_frontend_leader_bundle_lu_bu_ruler`, `3k_dlc05_frontend_leader_lu_bu_specialisation` and DLC05 voiceover/assets. These are possible entitlement-linked blockers; the engine's exact selection gating is not statically exposed.
- Base `factions_tables` marks `3k_main_faction_lu_bu` `category=playable` and assigns `3k_dlc05_permission_group_faction_lu_bu`. The group-to-permission junction maps it to unit permissions (including Lu Bu-specific units, default units, generals, and other recruitment sets). No frontend-selection mapping references this group in the inspected schemas/rows. Therefore this group is evidenced as a unit-permission mechanism, not a proven faction-selection gate. The official DLC lock reported by the user remains evidence of an entitlement issue in the official later-start chain, not proof that this unit group gates the 190 frontend.
- V0.1.1 adds the same 190–199 row at `db/frontend_factions_tables/@fgll_lu_bu_190_override`, keeping gameplay script/modules unchanged and not modifying ownership checks. User testing failed despite verified V0.1.1 installation, so fragment priority is insufficient.
- V0.1.2 keeps that priority pattern and the same script, but moves `sort_order` from 201 to 22 in `db/frontend_factions_tables/@fgll_lu_bu_190_early_order`. This tests frontend list placement only; runtime pending.
- Gao Gan is a static temporary-host candidate: 190E's main-campaign `start_pos_factions` row is `playable=true`; its frontend chain maps to `ironic_main_gao_gan_faction_leader`; its faction key is base-game-prefixed and its faction DB row uses the custom `ironic_gao_gan_faction` unit-permission group. It has starting territory, so V0.1's survival planner rejects it. A separate dev-only bootstrap could test character/diplomacy behavior, but would not exercise landless opening and has not been built.
- Sect Forge reviewed at pinned commit `c680252fbc5d11418147fb39b5f99330a3b47cbb`; GitHub reports no license and no root license file. Its code merges generated data into campaign startpos files instead of shipping a standalone startpos, but locates separate Steam Workshop 190E packs by IDs, unlike this single Epic all-in-one install. No code was copied. New-faction startpos compatibility against this exact Epic pack remains unverified and is a blocker to implementing `fgll_faction_flying_general` safely.
