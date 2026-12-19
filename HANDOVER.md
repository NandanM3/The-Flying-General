# Current handover — 2026-12-19

## Approved buff build checkpoint

User explicitly approved +5000 damage, -25 morale and AI scope, enabling the exact preview scope, plus commit/push. User separately approved updating only the obsolete disabled-configuration assertion; runtime safety checks unchanged. Ability override now packed:damage:splash_attack_damage:2500->7500;morale:stat_morale:-25.0. Records packed with no failures. Candidate release/Flying-General-V0.2.8-candidate-20261219T182234035065Z/fgll_190_mvp.pack; SHA-256 72e5d73562b24d72d0572a1c7ec9eb67dacfeecadc652e60c18728325c5d7ee0. Not installed or engine-tested. Next: manual new-campaign test to turn 8 and immediate sanitized log collection after quitting.


## Gaming-PC continuation: evidence and approval checkpoint

On feature/sword-for-hire-v028 at 44901fd, local environment configured (ignored tools/dev_env.local.ps1). Python 3.13.9, existing Lupa; portable tests 232 run, 215 passed, 17 skipped. Complete evidence from 53e2f79 reused and detailed ability/build/preview collected at 44901fd. See docs/diagnostics/2026-12-19-v028-evidence-2/README.md.

Records now pack successfully: failures=[], 562 localisation files decoded, text/db v1; installed field versions, targeting-only dilemma/incident precedents and employer factions confirmed. Candidate release/Flying-General-V0.2.8-candidate-20261219T181805873257Z/fgll_190_mvp.pack is 155396 bytes, SHA-256 19ca8ae0be8d3302444a0efdccef20e3d6252df564b746d14ee4598eafa8d43a. ability_override remains disabled:awaiting_ability_evidence; no deployment or engine verification.

Rage confirmed by local_en.pack name Rage of Lü Bu, land unit 3k_main_hero_fire_lu_bu and enable effect 3k_main_skill_rage_of_lu_bu. Filled disabled spec; preview passes: splash_attack_damage 2500 -> 7500, proposed stat_morale/add/-25 on its enemy-only 10-second phase. Precedent ironic_korea_ability_queens_night. Exact scope: effect:3k_dlc06_effect_attribute_cannot_dismount; effect:3k_main_skill_ability_recharge; effect:3k_main_skill_rage_of_lu_bu; land_unit:3k_main_hero_fire_lu_bu. AI and player holders both affected. No other shared phase abilities found. Enabling and accept_scope await user OK; no checks changed.

Next: user reviews README, diff and buff scope/value. Only after explicit approval enable and rebuild, then re-run portable tests before approved commit/push. No installation by agent. User manually tests a new campaign through turn 8, then quits for immediate sanitized log capture. Runtime collection and commit/push remain separately approval-gated.


## Latest verified status

Latest manual test: V0.2.7 (installed SHA-256 `6443c8a312c7bc1a03011557a3c8f5cd995468ad4a6c8c5542ca49c16a295bb6`, independently checked). User report (docs/NEXT_INCREMENT.md; manual observations, no FGLL log lines were found on collection): independence from Yuan Shao worked and caused war with Yuan Shao; still at war with Dong Zhuo; Lü Bu faction leader with a one-turn cooldown; the retained army holds Gao Gan, Gao Shun and Guo Yuan, not Lü Bu; one settlement kept; treasury 8000 (grant worked), -1000/turn then -1300/turn; a manual Lü Bu swap is offered for 3000 (completion not verified); Diaochan absent; salary-heavy court. V0.2.7 is a partial-success baseline, not a verified release.

User decision (2026-12-19): keep the settlement, deploy Lü Bu manually; finances, the employment loop, Diaochan, a Rage of Lü Bu buff and the story drafts come next. CLAUDE.md's priority paragraph was updated accordingly.

V0.2 was the first campaign that launched. V0.2.3 launched with Lü Bu and Diaochan in court, but opening goals were unmet. Launch success is not opening acceptance.

## Implemented but not engine-proven

V0.2.4 composes opening, existing mercenary and Momentum bootstraps. It includes retinue verification guards, removal of an invalid null-interface owning_military_force call, and consolidation of duplicate opening configuration keys. These changes and mocked opening success did not establish a working engine opening. Advanced court cleanup, Gao Gan mechanic suppression and custom Momentum UI remain incomplete.

The duplicate-companion regression was a fixture error: Python dictionaries reached Lua as userdata; the mock expected tables, producing two distinct CQIs with missing identity fields. Fixtures now use lua.table_from; mocks reject malformed identity. Production snapshot deduplicates consistent repeated CQIs only after checking court/character ownership and template consistency. Different living CQIs with the same template remain duplicates. Bootstrap/character_guard safety checks were not weakened.

## Historical artifacts (retained only on gaming PC)

| Candidate | SHA-256 | Evidence |
|---|---|---|
| V0.2 | 5f41d3cc8596fd9cbb69333b36ed57b6176393276597e7b3cb48dac341be73b9 | User confirmed campaign launch; incomplete opening |
| V0.2.3 | 7b2a6913d9df86757d1da57d8dc0df8635ddc6525296c59ee3cf4dd79fd85e32 | Launch/court observed; opening failed |
| V0.2.4 candidate | 40d0dfb6a1d6044cdd0ef1e59a242621b24e293a5c7e7d01ba09ba4464d36fec | Pack/compile checks, 123937 bytes; latest user test failed; installed hash was not independently matched |
| V0.2.5 candidate | f33d15bf25a53d592761fa647522b802e9a7db5909c746075db40fd7e6daf971 | Installed hash matched c8c80a6 build; legacy army wrapper a silent no-op |
| V0.2.6 candidate | 3c728abeef04af7013ba348d8c483b4ad2f0ab3cfe760435425004cd2ef19d65 | Installed hash matched bd04e5b build, 109731 bytes; aborted on nil `default_force_orientation_angle` |
| V0.2.7 candidate | 6443c8a312c7bc1a03011557a3c8f5cd995468ad4a6c8c5542ca49c16a295bb6 | Independence, war, leader, grant worked (user report); Lü Bu not in army; Diaochan absent |

Older versioned source/build scripts remain for regression diagnosis. Shared adapters have evolved, so rebuilding an older script may differ from its historical binary. No historical tag claims verification.

## V0.2.5 runtime result (engine evidence)

Confirmed in the engine: step 1 works (Lü Bu CQI 157 moved from **Dong Zhuo's** faction, where he commanded force 12, to Gao Gan and became leader). The move left him with no force. `cm:create_force_with_existing_general` raised no error and created nothing; all 8 polls saw no force; the opening blocked before companions, diplomacy and transfer, so the landless start never ran (`regions=1 regionless_bundle=false`). Treasury 3000 on turn 1; no turn 2/3 samples. Capabilities showed the methods exist, which says nothing about their contracts.

Investigation (public 3K interface reference + WH2/Troy campaign-manager docs; see VERIFIED_API.md): the wrapper is not in the 3K reference; documented versions take a `"character_cqi:N"` lookup string and an optional callback, not a bare CQI plus `'new_general', nil, 100`. The 3K-native path is `MODIFY_CHARACTER:create_force(region, units, x, y, id, health, orientation)` with `default_force_orientation_angle()`, observable through `ScriptedForceCreated`/`MilitaryForceCreated`. A 3K general leads at most six units; the old list had 14. There is no scripted character-cooldown API; `set_is_deployable` is the only deployment switch and `get_is_deployable()`/`is_deployed()` can observe it. Timing was not the defect, so the polling window was not raised.

## V0.2.8 candidate (branch feature/sword-for-hire-v028, runtime untested)

Builds `script/campaign/mod/zzzz_fgll_190_v028.lua` (log tag `[FGLL 190 V028]`) plus, when the evidence gates pass, the player-facing records. Implemented (mock-tested only):
- **Opening** = V0.2.7 minus the landless gift and minus the automatic Lü Bu join: independence, war with Dong Zhuo, read-only anchor army, Lü Bu leader (`STAGE lu_bu_deploy ok=true result=manual_by_player`), Gao Shun moved and offered a retinue slot, Diaochan, one-time funds. `END opening ...` summarises.
- **Diaochan**: all factions searched by template; one living instance is moved, created only if none exists (`create_character_from_template('general', '3k_general_water', template, false)`, doc-level), never resurrected, duplicates block. After 190E's MTU Dong-chain incident moves her to Dong Zhuo she is moved back, only if she had joined us.
- **Economy**: an `ECONOMY` line every turn up to 30, then every 5 (treasury start/now, game net since last turn, stipend and support paid, `projected_net_income`, `losing_money`, force upkeep, forces, regions, characters, deployed/undeployed) and `COURT` lines on turns 1–2. Read-only; unavailable methods report `unavailable`. No salary or court change.
- **Employment loop** (docs/MERCENARY_PLAN.md "V0.2.8"): offers by dilemma, one contract, stipend 1500/turn ledger-first (no double pay on reload), review/termination, rival offers/switching, automatic end on war/death, temporary support 700/turn ≤5 turns, status bundle, `PAY`/`CONTRACT`/`PROMPT`/`STATUS` lines.
- **Records** (`tools/records_v028.py`): 5 dilemmas, 12 incidents, 5 status bundles, 64 loc lines. Packed only if read-only gates against the installed data pass (every field fillable at the installed table versions, loc format/version/folder, loc key patterns confirmed on an installed record of each kind, a payload-free installed precedent whose option rows only target (its option signature and presentation fields are reproduced; no payload is invented), employer factions, no key or loc clash, reference bundle presentation). The build report lists failures; the script logs `RECORDS packed=` and, without records, `would_offer` lines only.
- **Rage of Lü Bu** (`tools/ability_override.py`, user direction 2026-12-19): a flat **+5000** on one verified damage field (`splash_attack_damage`, a phase `damage_amount` or a vortex damage field) plus **one morale stat row** on the ability's enemy-only phase, copied (stat and `how`) from an installed morale precedent with the same sign. **Disabled** until `references/ability_buff_v028.json` names the real record; the morale value is proposed from installed precedents and confirmed by the user. Refuses non-damage fields, non-morale stats, allied/shared phases, stats already present, before-value mismatches and any scope (land units, effects, other abilities) the user has not accepted exactly. Override files are `@fgll_v028_rage` fragments; precedence over 190E's fragment is unverified. No buff exists until it is enabled, packed and tested.
- **Evidence tools**: `tools/inspect_local_db.py` (versions, formats, events, factions, ability with name and key-fragment search, `stats --contains morale`, `eventkeys --contains X`), `tools/game_data.py` (read-only pack/loc access; `FGLL_GAME_DATA` skips mod and movie packs), extended `tools/find_call_shapes.py` (Gao Gan sections, `--only`); RPFM subset `references/schema_subset_3k.ron`.

Pending (not implemented): military access, protection, recruitment, replenishment, patron-side payment, court cleanup (needs the expense breakdown), isolated clone for a shared Rage record, Lü Bu Momentum (none runs in V0.2.8; the V0.2.3 module has not been packaged since V0.2.5), handling of Gao Gan's own 190E mechanic and Gao Gan-keyed scripted events (they still run: CLAUDE.md forbids disabling another mod's listeners; only the Diaochan incident is countered). Portable suite: 232 run, OK, 17 local-dependent skips.

## V0.2.8 gaming-PC evidence, run 1 (2026-12-19, docs/diagnostics/2026-12-19-v028-evidence; static, no game launch)

- 190E pack hash unchanged; V0.2.8 built with the script only. Installed table versions (dilemmas v1, incidents v1, option junctions v0, bundles v3, phases v32 and others) are in VERIFIED_API.md.
- Records gates failed on the first run for reasons in the gate design, now fixed: two installed fields (`icon_override`, `should_apply_payloads`) were not fillable; the bundle loc pattern was checked only on the reference bundle, whose loc is in the base English pack that was not scanned; the precedent rule demanded events without option rows (installed payload-free dilemmas use targeting-only option rows, which are now reproduced). Loc patterns for dilemmas/choices and incidents were confirmed on installed records.
- Static call shapes: `modify_faction(key):trigger_dilemma(key, true)` / `trigger_incident(key, true)` return a boolean; `context:choice()` is 0-based in base scripts; `dilemma_choice_made(query_faction, key)` returns a number. V0.2.8 now treats the 0-based index as authoritative and uses the crosscheck only when the index is unmapped (a difference is a `NOTE`, not a block).
- "Rage of" matched only MTU's Rage of Lü Ji (splash 5000, no phase damage), not Lü Bu's. The base English loc (`local_en.pack`) was not scanned; run 2 sets `FGLL_GAME_DATA` and also searches "Rage of Bu", "Lü Bu" and key fragments.

## V0.2.7 candidate (branch fix/independence-first-retained-army, merged; partial success per user report above)

Route chosen after comparing alternatives (docs/OPENING_ROUTES.md): no army is created. Stages, each logging its own `STAGE <name> ok=… result=…` line:
1. `independence` first, with no character or army involved: optional read-only precheck `can_apply_automatic_diplomatic_deal`, then the statically evidenced `diplomacy_manager:apply_automatic_deal_between_factions(host, Yuan Shao, data_defined_situation_vassal_declares_independence, true)`, then read-back (`get_vassal_master` nil, `is_vassal` not true) and whether it caused war with Yuan Shao.
2. `war_with_enemy`: kept if already at war (the observed start state), declared otherwise.
3. `anchor_army` (read-only): an existing Gao Gan army with a general, ≥3 units, not armed citizenry, fewest retinues used; one `ARMY` line per host army.
4. `lu_bu_leader`: the runtime-verified move + leader calls.
5. `lu_bu_join_army`: `MODIFY_MILITARY_FORCE:add_existing_character_as_retinue(cm:modify_character(cqi), true)` on the anchor army (documented only; method looked up first), then bounded read-only polling (8 × 0.5 s) of every observation (`military_force`, force `character_list`, retinue commanders, `is_deployed`). Gao Shun follows only if Lü Bu's request was made and a retinue slot is free; he never blocks anything.
6. `funds`: one-time grant to 5000 with before/after values.
7. `landless`: gifts the settlement to Yuan Shao only if independence is confirmed, the anchor army is alive, Lü Bu is leader and in that army, and Yuan Shao is alive and at peace with Gao Gan; re-checked before and after the gift. Otherwise `gate_blocked:<reasons>;settlements_kept=N` and the campaign stays playable.
Plus: `CAPABILITY` (which documented methods exist), `PROBE`, `PREFLIGHT` (duplicate/ownership guard per character), read-only `PATRON` lines for the mercenary plan, `TREASURY turn=1..4` with the vassal master, and one `END opening …` summary. An attempt marker is saved before the first mutation, so a reload never repeats a half-done opening. The shared V0.2.x bootstrap is no longer packaged (its preflight assumed Lü Bu commands his own army). Diaochan, court cleanup, army creation, mercenary and Momentum stay deferred; the mercenary stages are planned in docs/MERCENARY_PLAN.md.

Mock: now matches the V0.2.6 runtime (orientation method removed) and gained `drop_method` plus opt-in hypotheses (retinue cap 3, silent join no-op, retinue visible only in force lists, independence causing war, precheck result). A test confirms the unchanged V0.2.6 script fails under it with the exact runtime message. V0.2.7 tests cover each missing documented method, silent no-ops, a full army, no eligible army, duplicate Lü Bu, reload and turn-2 trace; in every failure case the settlement is kept. Portable suite: 169 run, 152 passed, 17 local-dependent skips.

## V0.2.6 candidate (branch fix/native-character-create-force, superseded; runtime: nil orientation method)

V0.2.5 order, fail-closed checks, polling window (8 × 0.5 s) and diagnostics, plus:
- Lü Bu's army is requested once via `MODIFY_CHARACTER:create_force(region, six-unit list, x, y, 'fgll_v026_lu_bu_force', 100, default_force_orientation_angle())`; the legacy wrapper is no longer called.
- A unit list over one retinue fails closed before any engine call.
- PROBE adds `lu_bu_deployable`/`lu_bu_is_deployed`; the request line logs deployability, orientation and id; `EVENT ScriptedForceCreated`/`EVENT MilitaryForceCreated` are logged (observation only).
- Landless start unchanged and still gated: settlements go to Yuan Shao and the regionless bundle applies only after Lü Bu's army and both companions are confirmed. Tests assert zero regions plus bundle at the end and on turn 2, and no transfer if the army never appears.
- Mock gained opt-in switches modelling the V0.2.5 observations (legacy wrapper no-op, Lü Bu starting as a Dong Zhuo commander, move strips his force) and constraints (six-unit cap, deployability). A test confirms the unchanged V0.2.5 script reproduces the exact runtime failure under them.
- `tools/find_call_shapes.py`: read-only finder for real call shapes in locally extracted base/190E Lua.
Portable suite: 147 run, 130 passed, 17 local-dependent skips.

Open uncertainty: `create_force` argument types (health 100 vs 1.0, numeric vs string coordinates) and whether the unit keys are valid are documentation-level assumptions until the finder output or the manual test confirms them.

## V0.2.5 opening diagnostic candidate (merged in c8c80a6; superseded by the runtime result above)

Static diagnosis of the V0.2.4 symptoms (hypothesis, not engine evidence): every reported symptom matches the opening stopping at step 2, creating Lü Bu's force. Step 1 (`ensure_leader`) moves Lü Bu into the host, which fits "undeployed, on cooldown". Nothing from step 3 onward ran: Diaochan was not placed, no court cleanup, vassalage intact, settlements kept. The Dong Zhuo war is probably Gao Gan's own 190 start state. The shared bootstrap then blocks at its own preflight and changes nothing. The V0.2.4 force step uses `get_valid_spawn_location_in_region` and `create_force_with_existing_general` (neither is in VERIFIED_API.md) and fails if the force is not visible in the same tick. The mock created forces synchronously and ignored deployment state, so mocked success could not catch this. The treasury failure cannot be explained from source because `ensure_treasury` (step 7) was never reached. It needs values.

V0.2.5 keeps V0.2.4's opening order and fail-closed checks. Changes:
- The force is requested once, then confirmed by bounded polling (`cm:callback`, 8 × 0.5 s) before any companion, diplomacy or settlement step. A timeout blocks before any transfer.
- Every unverified engine call is labelled in BLOCKER text, e.g. `army_failed:create_force_with_existing_general:<engine error>`.
- Read-only `CAPABILITY`, `START_STATE`, `PROBE stage=…`, `POLL` and `TREASURY turn=N` (turns 1–4) log lines.
- Mercenary and Momentum bootstraps are not packaged (deferred). State groups are versioned `fgll_v025_*`, script path `zzzz_fgll_190_v025.lua`.
- The shared bootstrap now runs at 6.0 s, after the polling window.
V0.2.4 sources and builder are unchanged. The mock gained an opt-in clock and an opt-in asynchronous-force model (default behaviour unchanged). Portable suite: 135 run, 118 passed, 17 local-dependent skips.

## Next task

Development continues on the gaming PC: start with **next_step.md** (state, rules, setup, ordered work). Summary of the V0.2.8 steps there, in this order (exact commands in docs/LOCAL_BUILD.md, "V0.2.8"):
1. Evidence run 2 (read-only, no game launch, branch `evidence/v028-gaming-pc-2`, folder `docs/diagnostics/2026-12-19-v028-evidence-2/`) with `FGLL_GAME_DATA` set to the game's `data` folder so `local_en.pack` is scanned: `inspect_local_db.py versions`, `formats`, `ability`, `ability --key-contains lu_bu --key-contains rage --limit 12`, `ability --key <candidate>` for up to 3 plausible Rage of Lü Bu keys, `stats --contains morale`, `eventkeys --contains gao_gan` and `lu_bu`, `find_call_shapes.py --only gao_gan_faction_key,gao_gan_named --max 60`, `records_v028.py`, `build_local.py`.
2. Claude then fills `references/ability_buff_v028.json` (record, expected before-value, morale precedent and proposed value) and lists the scope for the user to accept, and fixes any remaining records gate failure.
3. Manual test in a new 190 Gao Gan campaign to the start of turn 8 (checklist in docs/LOCAL_BUILD.md); collect `lua_mod_log.txt` before relaunching the game.

What it resolves: whether script-triggered dilemmas/incidents and status bundles work (records gates + `PROMPT launched=`), whether the 0-based `choice()` matches the button pressed (`CHOICE` line), whether `increase_treasury` stipends hold (`PAY ... detail=paid:before=;after=`), the court/army expense split (`ECONOMY`/`COURT` + tooltip), whether Diaochan arrives once, the real Rage of Lü Bu record and a morale precedent for the buff, and which 190E scripts and events are keyed to Gao Gan.

Migration adds only portability wrappers, explicit local-test prerequisites, documentation and CI. See docs/MIGRATION_AUDIT.md for validation results. No game installation, saves or original ModLab files changed.


## Latest user direction: playable employment compromise

See docs/NEXT_INCREMENT.md for V0.2.7 manual observations, accepted retained settlement/manual deployment, economic and mercenary priorities, requested ability buff and original story drafts. This supersedes the strict landless-first gate. V0.2.8 implements the parts listed above; all of it is mock-tested only until the gaming-PC test.
