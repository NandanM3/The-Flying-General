# Experimental-system integration requirements

Status: pure-rule modules and mocked tests are in place. No experimental system is wired into the V0.2 bootstrap, release pack, campaign configuration or saved state. No engine behavior below is claimed as verified.

## Module boundaries

All modules under `src/systems/` take explicit tables and return plans/intents. They do not call the campaign manager, register listeners, write saved values, or assume campaign initialization succeeded.

| Module | Inputs / output | Adapter and persistence still required |
| --- | --- | --- |
| `territory_policy.lua` | Patron key, configured region keys, current region-owner map and patron diplomacy facts -> eligible owned regions or blockers | Query region ownership, patron liveness and war state at a reconciled point; reject incomplete snapshots |
| `mercenary_contracts.lua` | Contract terms, contract state, turn/treasury and objective observations -> accept/progress/settle plan plus stable transaction intents | Offer UI or event source, objective observers, treasury read/write, payment idempotency, and versioned contract state |
| `patronage.lua` | Patron offer, active-patron state and relationship facts -> accept/retain/end plan | Choice/UI source, liveness/diplomacy queries, state serialization; no private calls into recruitment/recovery |
| `recruitment.lua` | Configured roster, territory eligibility, unit request, treasury and explicit adapter capabilities -> recruit intent or blocker | A tested, supported recruitment access mechanism, cost/refund handling, roster DB/localization and recruitment UI/API. Access treaties must not be assumed to provide recruitment |
| `recovery.lua` | Configured, project-owned effect keys, eligibility and observed owned-effect state -> add/remove intents | Effect DB rows and game-compatible application/removal API. Remove only project-owned keys; define supply semantics and reconcile after reload |
| `momentum.lua` | Bounds, ordered thresholds, state and stable event identities -> bounded value and at most one active-band transition intent | Versioned state, event identity source, adapter for non-stacking threshold effects and UI; decide whether event-ledger compaction is safe |
| `narrative_events.lua` | Content records using localization keys, declarative facts/conditions and typed consequences -> available dialogue/choices or consequence intents | Incident/dilemma UI, localization/DB records, condition fact snapshots, consequence executor and once-only event state. Story text/choices remain author-supplied |

## Integration sequence once V0.2 is manually confirmed

1. Keep V0.2 frozen and manually test it in a new, dedicated campaign with the profile/EOS/cloud/save-mirror isolation in `ROLLBACK.md`.
2. Do not mix experimental modules into the V0.2 pack. Begin a separate experimental build only after the user confirms the V0.2 campaign opens and the host transition behaves as intended.
3. Add a namespaced, versioned state codec/migration for each persistent module or a reviewed aggregate format. Reject corrupt/future state; never replay settlement payments or one-off rewards on load.
4. Add adapters only for APIs and database assets that have documented call shapes. Adapter capability checks must fail closed before mutation.
5. Reconcile contract expiry, patron death/war, lost region eligibility and Momentum thresholds at defined listener/reload points. Cleanup must remove only effects owned by this add-on and must not depend on narrative firing.
6. Add in-game diagnostics and dedicated campaign scenarios for save/reload, callback ordering, objective duplication, payment deduplication, recruitment, replenishment/supplies, expiry, betrayal, and effect cleanup.
7. Release only after compatibility, entitlement, user-interface, save/reload and rollback checks; pure Lua tests are not runtime verification.

## Current unresolved engine and asset requirements

- V0.2's transfer of all host settlements, faction survival with zero regions, retention of the army and AI behavior are not runtime verified. A partial region transfer can leave a partially converted campaign; the current release must be treated as an experimental baseline and a failed transition requires stopping the test, not assuming recovery.
- Whether `settlement_gifted_as_if_by_payload`, `assign_faction_leader`, and `add_existing_character_as_retinue` work for this exact configuration is unverified even though related 190E call shapes were statically observed.
- The current `3k_dlc04_effect_bundle_free_force` is a 190E-owned bundle and its useful recruitment/replenishment/supply semantics for Gao Gan/Lu Bu are unknown. New systems must use configured assets and must not alter shared regionless effects.
- Recruitment needs compatible DB permission/access rows or another proven mechanism; this rule module deliberately does not provide one.
- Replenishment and supply benefits need campaign-specific effect-bundle records and verified attach/remove/expiry behavior. Lua-side plans do not create DB effects.
- Narrative incidents/dilemmas need correct campaign DB records, localization and unique state; the framework does not fabricate story content or engine callbacks.
- No module is integrated, packaged, deployed, DLC-dependent by default, or verified in game.
