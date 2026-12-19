# Mercenary / patronage plan ("Sword for Hire"), staged

Status 2026-12-19: planned, not implemented in any packaged build. Nothing here claims working patronage. The pure planners already in the repository (`src/systems/patronage.lua`, `mercenary_contracts.lua`, `recruitment.lua`) are mock-tested logic only; the V0.2.2 adapter (`src/adapters/three_kingdoms_mercenary_v022.lua`) has never run in the engine.

Prerequisite (V0.2.7 opening): Gao Gan host independent of Yuan Shao, at war with Dong Zhuo, Lü Bu leader and in a living army. Landless is preferred but not required to start M1–M3.

Evidence levels: runtime / static / doc, as in docs/OPENING_ROUTES.md.

## M1. Patron selection

- Candidates: configured factions (Yuan Shao, Cao Cao, Liu Bei, Sun Jian to start) filtered at runtime to alive, non-human, at peace with the host, not Dong Zhuo.
- First version: one patron chosen by script from the filtered list (no UI). A player-facing choice (dilemma or diplomacy treaty) comes later.
- Engine pieces: faction queries and `is_at_war_with` (runtime); acceptance logic `patronage.plan_accept` (pure).
- **V0.2.7 already collects evidence**: one read-only `PATRON` line per candidate (alive, at war, vassal master, existing access, and whether the engine would accept a military-access deal now). Nothing is offered.
- Needs engine evidence: whether the native `treaty_components_mercenary_contract*` components exist in this Epic + 190E install and can be offered to/by Gao Gan (DB rows; the V0.2.2 adapter assumed them). Until confirmed, the contract is tracked in our saved state, not as a game treaty.

## M2. Recurring pay

- Each host `FactionTurnStart` while a contract is active: `MODIFY_FACTION:increase_treasury(stipend)` on the host (doc); optionally `decrease_treasury` on the patron (doc). One payment per contract per turn, keyed in saved state (`mercenary_contracts` intents) so reloads cannot double-pay.
- **V0.2.7 gives the first runtime data point**: the `funds` stage calls `increase_treasury` once and logs before/after; `TREASURY turn=1..4` shows whether the change persists.
- Needs engine evidence: patron-side `decrease_treasury`, and whether upkeep of a landless army outruns a stipend (turn 2–4 trace).

## M3. Protection / access

- Military access from the patron: `diplomacy_manager:apply_automatic_deal_between_factions(host, patron, "data_defined_situation_military_access", true)`, confirmed by `has_specified_diplomatic_deal_with("treaty_components_military_access", patron)` (deal key used by the V0.2.2 adapter; its source citation must be confirmed by the finder before use).
- Protection (non-aggression/alliance): deal keys unknown. Needs the list of `data_defined_situation_*` automatic-deal keys from the local DB before any call.

## M4. Recruitment / replenishment

- Replenishment: 190E's regionless bundle `3k_dlc04_effect_bundle_free_force` (applied by 190E itself at zero regions; 190E rows add foreign-land replenishment). Needs evidence: unit strength across turns while landless (a unit-health query must be confirmed first).
- Recruitment: the 3K reference has no "add unit to army" method on MODIFY_MILITARY_FORCE. Options, all needing evidence: (a) can a landless host recruit while inside a patron's territory with access? (manual in-game check); (b) patron-granted reinforcements via army creation (blocked until a verified creation path exists, see docs/OPENING_ROUTES.md route A/C).
- No claim of working recruitment from the bundle tooltip.

## M5. Termination / switching

- End: contract expiry or player choice ends the stipend in saved state; if a game treaty exists, break it with `data_defined_situation_break_deal` and `deal_cqi:<cqi>` (static: base mercenary-treaty script) after reading the deal cqi from `QUERY_FACTION:diplomatic_deal_list()` (doc, call shape unverified).
- Switch: terminate, cooldown turns, then a new M1 offer excluding the former patron.
- Betrayal (war on the former patron) via `diplomacy_manager:force_declare_war` (static), with consequences deferred to the narrative milestone.

## Order of work after the opening passes

1. M2 stipend + M3 access with a script-chosen patron (nearest to verified calls; one manual test).
2. M1 player choice and M5 termination/switching.
3. M4 recruitment/replenishment, once its evidence questions are answered.
Each step: versioned files, mock tests including missing methods, and a manual test that says exactly what it resolves.
