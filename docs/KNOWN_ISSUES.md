# Known issues and failed approaches

Confirmed current manual failures are listed once in HANDOVER.md. Their exact runtime causes remain open; do not infer engine success from mocks.

- Official Lü Bu frontend selection remained inaccessible. Faction-row/year/fragment-priority changes did not solve it. Use Gao Gan host; do not bypass DLC ownership.
- has_military_force() was incorrectly treated as sufficient evidence of retinue attachment. A null-interface owning_military_force() call aborted conversion before independence/territory transfer. V0.2.4 source attempts corrections; current engine acceptance still failed.
- V0.2.4/V0.2.5 created Lü Bu's army with `cm:create_force_with_existing_general(<bare cqi>, …, 'new_general', nil, 100)`. V0.2.5 runtime proved it a silent no-op (no error, no force in 4 s). The wrapper is absent from the 3K interface reference and the call matched no documented shape; the 14-unit list also exceeded one 3K retinue (six units). Polling longer would not fix it. V0.2.6 uses MODIFY_CHARACTER:create_force with six units; argument types still need local confirmation.
- V0.2.6 called `MODIFY_CHARACTER:default_force_orientation_angle()`, documented in the public 3K reference, but nil at runtime (`attempt to call method ... (a nil value)`), so native `create_force` was never reached. Lesson: documented methods are capability-checked before use and the missing-method path is tested. V0.2.7 creates no army: it keeps an existing Gao Gan army and joins Lü Bu to it (see docs/OPENING_ROUTES.md).
- The V0.2.4–V0.2.6 opening ran independence only after Lü Bu's army existed, so vassalage was never attempted at runtime. V0.2.7 runs independence first and on its own.
- Duplicate Lua opening keys silently discarded fields. Consolidated source still requires runtime validation.
- Duplicate-companion fixture dictionaries were userdata in Lua, not valid characters. Corrected fixture and ownership checks are preserved; no safety weakening.
- V0.2.3 accidentally omitted mercenary integration. V0.2.4 includes the modules, but employer gameplay is unverified and deferred behind the opening gate.
- Native Gao Gan mechanic remains and Momentum lacks a custom visible tracker. Court/army cleanup is incomplete.
- A local helper named build_v024_release.py wrote text rather than a real PFH5 pack. It is intentionally excluded. Use tools/build_local.py.
- Regionless bundle tooltip does not prove working recruitment/replenishment. Treasury failure needs concrete before/after values and effect evidence.

Hypotheses to investigate, not established causes: listener ordering, asynchronous transfer/deployment completion, faction/retinue observation timing and interaction with 190E startup callbacks. Obtain targeted evidence before changing APIs.

## V0.2.7 / V0.2.8 (2026-12-19)

- V0.2.7 (user report): Lü Bu became leader but stayed in court with a one-turn cooldown; `add_existing_character_as_retinue` did not put him into the retained army (the army holds Gao Gan, Gao Shun, Guo Yuan). Accepted: V0.2.8 leaves his deployment to the player (manual swap offered for 3000; completion not yet confirmed).
- V0.2.7: no FGLL lines were found in `lua_mod_log.txt` when collected later; the log is likely rewritten per game session. Collect it straight after the test.
- V0.2.7: -1000 then -1300 gold per turn with the settlement kept; the split between court salaries and army upkeep is unknown. V0.2.8 adds read-only `ECONOMY`/`COURT` lines and bounded support; it changes no salary and dismisses nobody until the split is known.
- V0.2.7: Diaochan absent. V0.2.8 moves or creates her (doc-level `create_character_from_template`); whether the created character lands in court and whether 190E's MTU Dong-chain incident pulls her to Dong Zhuo again are open.
- V0.2.8 dilemmas/incidents/bundles depend on unverified assumptions: `trigger_dilemma`/`trigger_incident` exist on MODIFY_FACTION and return true when launched; dilemmas with choice rows but no payloads/option junctions display and fire `DilemmaChoiceMadeEvent`; `choice()` is 0-based (cross-checked with `dilemma_choice_made` when available; a mismatch blocks the choice instead of guessing); loc key patterns. The records gates check what installed data can show; the manual test checks the rest.
- Rage of Lü Bu: record, damage semantics and sharing unknown; the override stays disabled until inspected. If the record is shared with other abilities, the guard refuses; an isolated clone is not implemented yet.
