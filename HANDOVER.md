# Current handover — 2026-12-19

## Latest verified status

User's latest V0.2.4 manual test: Lü Bu undeployed/on cooldown; Diaochan absent; inherited Gao Gan court/army and settlements remain; Yuan Shao vassalage remains; Dong Zhuo war active; treasury broken; ending turns works. No subsequent successful manual test is known. Source was migrated without gameplay changes.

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

## V0.2.5 opening diagnostic candidate (branch fix/opening-force-diagnostics, runtime untested)

Static diagnosis of the V0.2.4 symptoms (hypothesis, not engine evidence): every reported symptom matches the opening stopping at step 2, creating Lü Bu's force. Step 1 (`ensure_leader`) moves Lü Bu into the host, which fits "undeployed, on cooldown". Nothing from step 3 onward ran: Diaochan was not placed, no court cleanup, vassalage intact, settlements kept. The Dong Zhuo war is probably Gao Gan's own 190 start state. The shared bootstrap then blocks at its own preflight and changes nothing. The V0.2.4 force step uses `get_valid_spawn_location_in_region` and `create_force_with_existing_general` (neither is in VERIFIED_API.md) and fails if the force is not visible in the same tick. The mock created forces synchronously and ignored deployment state, so mocked success could not catch this. The treasury failure cannot be explained from source because `ensure_treasury` (step 7) was never reached. It needs values.

V0.2.5 keeps V0.2.4's opening order and fail-closed checks. Changes:
- The force is requested once, then confirmed by bounded polling (`cm:callback`, 8 × 0.5 s) before any companion, diplomacy or settlement step. A timeout blocks before any transfer.
- Every unverified engine call is labelled in BLOCKER text, e.g. `army_failed:create_force_with_existing_general:<engine error>`.
- Read-only `CAPABILITY`, `START_STATE`, `PROBE stage=…`, `POLL` and `TREASURY turn=N` (turns 1–4) log lines.
- Mercenary and Momentum bootstraps are not packaged (deferred). State groups are versioned `fgll_v025_*`, script path `zzzz_fgll_190_v025.lua`.
- The shared bootstrap now runs at 6.0 s, after the polling window.
V0.2.4 sources and builder are unchanged. The mock gained an opt-in clock and an opt-in asynchronous-force model (default behaviour unchanged). Portable suite: 135 run, 118 passed, 17 local-dependent skips.

## Next task

Gaming PC: build V0.2.5 with `python tools/build_local.py`, install it manually and start a dedicated new 190 Gao Gan campaign. Return:
1. build-report sha256 and the installed pack's SHA-256;
2. every log line containing `[FGLL 190 V025` from turn 1 through the start of turn 3, plus any Lua error/stack lines adjacent to them (sanitized per docs/REMOTE_DEBUGGING.md);
3. opening checklist on turn 1 after ~10 s: Lü Bu leader? on map with army (unit count)? Diaochan/Gao Shun in his army? vassal of Yuan Shao? at war with Dong Zhuo? settlements owned? treasury value;
4. treasury shown in the UI at turn 1, turn 2 and turn 3, and the income/upkeep breakdown tooltip if it looks wrong.

Decide the next fix from the first BLOCKER and the PROBE/POLL lines: e.g. missing method (`CAPABILITY … =nil`), engine error from `create_force_with_existing_general`, force appearing late (polling works), or never (switch to a proven creation path such as 190E's `spawn_character_create_army`, after confirming its signature locally; `CAPABILITY global.spawn_character_create_army` reports whether it is reachable). Do not assume the asynchronous hypothesis is correct until the POLL lines show it.

Migration adds only portability wrappers, explicit local-test prerequisites, documentation and CI. See docs/MIGRATION_AUDIT.md for validation results. No game installation, saves or original ModLab files changed.
