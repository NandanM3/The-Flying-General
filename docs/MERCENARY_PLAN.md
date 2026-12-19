# Mercenary / patronage plan ("Sword for Hire"), staged

Status 2026-12-19: M1 (player choice), M2 (host-side stipend) and M5 (termination/switching) are implemented in the V0.2.8 candidate (branch `feature/sword-for-hire-v028`), mock-tested only; nothing here is engine-verified. M3 (protection/access), M4 (recruitment/replenishment) and patron-side payment remain pending. The older pure planners (`src/systems/patronage.lua`, `mercenary_contracts.lua`, `recruitment.lua`) and the V0.2.2 adapter are not used by V0.2.8 (the adapter enabled DLC mercenary treaty components; not reused).

Prerequisite (V0.2.7 user test, docs/NEXT_INCREMENT.md): Gao Gan host independent of Yuan Shao (and at war with it), at war with Dong Zhuo, Lü Bu leader. The settlement is kept and Lü Bu is deployed manually (accepted compromise).

## V0.2.8 implementation (sword for hire)

Pure rules: `src/systems/employment.lua` (state, eligibility, contract reconcile, payment intents, prompts, choices, codec). Engine calls: `src/adapters/three_kingdoms_employment_v028.lua`. Turn loop: `src/bootstrap_v028_turns.lua`. Text: `src/campaigns/flying_general/story_v028.lua`; records: `tools/records_v028.py`.

- **Board**: opens once the host has no vassal master (`BOARD opened`, story "A Spear Without a Master"). No automatic employer, no tribute, no vassalage.
- **Eligibility** (each turn, from faction queries): alive, not human, not at war with the host, not Dong Zhuo, not the current employer, not in rehire cooldown, not recently declined. Reasons are logged per employer (`PROMPT none reason=`). Yuan Shao is eligible only once the war from independence has ended.
- **Offers**: at most one dilemma per turn, rotating through eligible employers; FIRST accepts, SECOND declines (no offer from that employer for `decline_cooldown` turns). An unanswered prompt expires after `pending_expiry_turns`.
- **One active contract**; accepting a rival offer ends the current one (`switched`) and starts the new one. Rival offers come every `rival_interval` turns while employed.
- **Stipend**: at most once per contract per turn, from the turn after acceptance. The ledger (contract id + turn) is saved *before* the treasury call, so a reload never pays twice; a failed payment is logged and not retried that turn. Each payment logs treasury before/after.
- **Review** ("The Weight of an Oath") every `review_interval` turns: "Our service is finished" ends the contract (stipend stops, `rehire_cooldown` before that employer offers again, no other penalty); "We honour the agreement" keeps it.
- **Automatic end**: employer destroyed, human, or at war with the host → contract ends, `CONTRACT ended` + notice incident; no payment that turn. Unknown facts never pay (`employer_unknown:no_payment`).
- **Temporary support** (separate from employer pay, logged as `PAY kind=support`): only while unemployed, from turn 2, at most 5 turns and 3500 gold in total, ends for good at the first contract.
- **Status**: one effect bundle (no effects, text only) for "no patron" or "serving <employer>"; only our own bundles are added/removed.
- **Story**: Spear (board opens), Red Hare (first contract, Diaochan or Gao Shun variant, with the actual terms from config), Silver Before Blood (after the first verified payment of each contract; never pays), Letter Beneath the Lamp (after Diaochan joins), Oath (the review dilemma). Each once, tracked in saved state.
- Without packed records (gates failed) the loop still pays support and logs `PROMPT ... launched=false detail=would_offer:records_not_packed`; no dilemma is triggered with a missing key.

## V0.2.8 balance (provisional, from the V0.2.7 report)

Observed: treasury 8000 after the one-time grant, -1000/turn at first, later -1300/turn, settlement kept (its income is already inside that figure). Expense attribution (court salaries vs army upkeep) is unknown: the `ECONOMY` and `COURT` lines plus the in-game tooltip must supply it.

| Item | Value | Net vs -1300 |
|---|---|---|
| Stipend, every employer | 1500/turn | +200/turn |
| Temporary support (unemployed) | 700/turn, ≤5 turns, ≤3500 total | -600/turn |
| Worst case before any contract (turns 2–6) | 5 × -600 | -3000 from 8000 |

No salary is changed globally and nobody is dismissed: court cleanup waits for the expense breakdown. Values live in `config_v028.lua`; adjust after the first manual test.

## Pending (not implemented, never promised in text)

Military access, protection, recruitment, replenishment and patron-side payment (`pending_benefits` in config). The offer text says so explicitly.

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
