# Current handover — 2026-12-19

## Latest verified status

Latest manual test: V0.2.5 (installed SHA-256 `f33d15bf25a53d592761fa647522b802e9a7db5909c746075db40fd7e6daf971`, built from c8c80a6). Same visible result as V0.2.4: Lü Bu in court on cooldown, no army; opening blocked. Sanitized log: docs/diagnostics/2026-12-19-v025-runtime.txt. No successful opening yet.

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

Older versioned source/build scripts remain for regression diagnosis. Shared adapters have evolved, so rebuilding an older script may differ from its historical binary. No historical tag claims verification.

## V0.2.5 runtime result (engine evidence)

Confirmed in the engine: step 1 works (Lü Bu CQI 157 moved from **Dong Zhuo's** faction, where he commanded force 12, to Gao Gan and became leader). The move left him with no force. `cm:create_force_with_existing_general` raised no error and created nothing; all 8 polls saw no force; the opening blocked before companions, diplomacy and transfer, so the landless start never ran (`regions=1 regionless_bundle=false`). Treasury 3000 on turn 1; no turn 2/3 samples. Capabilities showed the methods exist, which says nothing about their contracts.

Investigation (public 3K interface reference + WH2/Troy campaign-manager docs; see VERIFIED_API.md): the wrapper is not in the 3K reference; documented versions take a `"character_cqi:N"` lookup string and an optional callback, not a bare CQI plus `'new_general', nil, 100`. The 3K-native path is `MODIFY_CHARACTER:create_force(region, units, x, y, id, health, orientation)` with `default_force_orientation_angle()`, observable through `ScriptedForceCreated`/`MilitaryForceCreated`. A 3K general leads at most six units; the old list had 14. There is no scripted character-cooldown API; `set_is_deployable` is the only deployment switch and `get_is_deployable()`/`is_deployed()` can observe it. Timing was not the defect, so the polling window was not raised.

## V0.2.6 candidate (branch fix/native-character-create-force, runtime untested)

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

1. Gaming PC, before building: `python tools/find_call_shapes.py` and return the reviewed output, especially `character_create_force` call lines, the `def spawn_character_create_army` excerpt, `default_force_orientation_angle` uses and the unit-key counts. Claude compares them with the V0.2.6 call and adjusts argument types or units if they differ.
2. Then build V0.2.6 (`python tools/build_local.py`), install manually, start a dedicated new 190 Gao Gan campaign and return: installed SHA-256; every `[FGLL 190 V026` line from turn 1 to the start of turn 3 plus adjacent Lua errors (sanitized); the opening checklist (Lü Bu leader and on the map with an army and unit count, Diaochan and Gao Shun in it, vassalage, Dong Zhuo war, settlements owned, regionless bundle); treasury in the UI on turns 1–3 with the income/upkeep tooltip.
3. Next fix from evidence: a labelled `modify_character.create_force` error means the argument shape; `deployable=false` with no force means a deployment constraint; an `EVENT` line without a force means confirmation logic; a force without the companions means retinue attachment. Treasury remains a separate, unresolved item.

Migration adds only portability wrappers, explicit local-test prerequisites, documentation and CI. See docs/MIGRATION_AUDIT.md for validation results. No game installation, saves or original ModLab files changed.
