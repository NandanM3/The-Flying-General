# Current handover — 2026-12-19

## Latest verified status

Latest manual test: V0.2.6 (installed SHA-256 `3c728abeef04af7013ba348d8c483b4ad2f0ab3cfe760435425004cd2ef19d65`, built from bd04e5b). Lü Bu's move to Gao Gan and leadership worked again; the opening then aborted because `MODIFY_CHARACTER:default_force_orientation_angle` is nil at runtime, before native `create_force` ran. Vassalage, war, companions and settlements were never touched. Sanitized log: docs/diagnostics/2026-12-19-v026-runtime.txt. No successful opening yet.

User priority change (docs/diagnostics/2026-12-19-v026-result-and-next-task.md): Lü Bu need not be the first general; leaving Yuan Shao's vassalage, a viable army and the mercenary objective come first. CLAUDE.md's "Immediate priority" paragraph predates this change and still lists the old opening; the user may want to update it.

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

Older versioned source/build scripts remain for regression diagnosis. Shared adapters have evolved, so rebuilding an older script may differ from its historical binary. No historical tag claims verification.

## V0.2.5 runtime result (engine evidence)

Confirmed in the engine: step 1 works (Lü Bu CQI 157 moved from **Dong Zhuo's** faction, where he commanded force 12, to Gao Gan and became leader). The move left him with no force. `cm:create_force_with_existing_general` raised no error and created nothing; all 8 polls saw no force; the opening blocked before companions, diplomacy and transfer, so the landless start never ran (`regions=1 regionless_bundle=false`). Treasury 3000 on turn 1; no turn 2/3 samples. Capabilities showed the methods exist, which says nothing about their contracts.

Investigation (public 3K interface reference + WH2/Troy campaign-manager docs; see VERIFIED_API.md): the wrapper is not in the 3K reference; documented versions take a `"character_cqi:N"` lookup string and an optional callback, not a bare CQI plus `'new_general', nil, 100`. The 3K-native path is `MODIFY_CHARACTER:create_force(region, units, x, y, id, health, orientation)` with `default_force_orientation_angle()`, observable through `ScriptedForceCreated`/`MilitaryForceCreated`. A 3K general leads at most six units; the old list had 14. There is no scripted character-cooldown API; `set_is_deployable` is the only deployment switch and `get_is_deployable()`/`is_deployed()` can observe it. Timing was not the defect, so the polling window was not raised.

## V0.2.7 candidate (branch fix/independence-first-retained-army, runtime untested)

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

1. Gaming PC, read-only, no game launch (verifies the new call shapes against the installed scripts):
   `git fetch origin`, `git switch fix/independence-first-retained-army`, `git pull --ff-only`, set `FGLL_LOCAL_DATA`, then `python tools/find_call_shapes.py | Out-File -Encoding utf8 $env:TEMP\fgll_call_shapes.txt`. Return (reviewed, short call lines only) the sections `def apply_automatic_deal_between_factions`, `can_apply_automatic_diplomatic_deal`, `is_vassal`, `get_modify_military_force`, `add_existing_character_as_retinue`, `military_force_retinues`, `settlement_gifted_as_if_by_payload` and `def spawn_character_create_army`.
   Stop and send the output instead of testing if: the manager's parameters are not (primary, target, deal, silent); a base call passes `add_existing_character_as_retinue` anything other than (modify character, boolean); or `get_modify_military_force` is never called with a query force.
2. Otherwise build V0.2.7 (`python tools/build_local.py`), install manually, start a dedicated new 190 Gao Gan campaign, play to the start of turn 3, and return: installed SHA-256; every `[FGLL 190 V027]` line plus adjacent Lua errors (sanitized); in the UI: vassal of Yuan Shao?, at war with Yuan Shao?, at war with Dong Zhuo?, faction leader, which army Lü Bu is in (and that army's general) and whether he appears on the map, Gao Shun, settlements owned, regionless bundle, treasury turns 1–3 with the income/upkeep tooltip.
3. What the result resolves: `STAGE independence` answers whether the deal ends vassalage on turn 1 by itself and whether it causes war with Yuan Shao; `STAGE lu_bu_join_army` answers whether `add_existing_character_as_retinue` deploys a court character into an existing army and how the engine exposes a retinue general; `STAGE funds` + `TREASURY` answer whether `increase_treasury` works and holds; `STAGE landless` answers whether the gift works once every guard is satisfied (or names the guard that held); `PATRON` lines give M1/M3 evidence for the mercenary plan.

Migration adds only portability wrappers, explicit local-test prerequisites, documentation and CI. See docs/MIGRATION_AUDIT.md for validation results. No game installation, saves or original ModLab files changed.


## Latest user direction: playable employment compromise

See docs/NEXT_INCREMENT.md for V0.2.7 manual observations, accepted retained settlement/manual deployment, economic and mercenary priorities, requested ability buff and original story drafts. This supersedes the strict landless-first gate. These new features are specifications, not implemented functionality.
