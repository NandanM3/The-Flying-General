# Opening routes compared (2026-12-19, after the V0.2.6 failure)

Question: what is the smallest evidence-backed route to a playable opening that is not a Yuan Shao vassal, keeps a viable army and leads into the mercenary campaign?

Evidence levels used below: **runtime** = seen in our own V0.2.5/V0.2.6 logs; **static** = observed in base-game or installed 190E scripts on the gaming PC (references/VERIFIED_API.md); **doc** = public 3K interface reference only (https://chadvandy.github.io/tw_modding_resources/3k/scripting_doc.html, community-maintained, game version not stated, documentation not runtime evidence; V0.2.6 proved a documented method can be nil at runtime).

## Search for public working examples

- Public code search for the identifiers involved (`add_existing_character_as_retinue`, `create_force_with_general`, `vassal_declares_independence`, `apply_automatic_deal_between_factions`, `spawn_character_create_army`, `treaty_components_mercenary_contract`, `get_modify_military_force`, `default_force_orientation_angle`) returned nothing usable on 2026-12-19: grep.app rate-limited every request (HTTP 429); Sourcegraph returned 0 matches with a partial-index warning. Web search found no public 3K repository using these calls. This is "not found", not "does not exist".
- The only compatible working sources available are therefore the base-game and 190E scripts already installed on the gaming PC. They are proprietary: they may be read locally for call shapes, never copied into this repository. `tools/find_call_shapes.py` prints only short call lines and signatures for review.
- Sect Forge (no licence) remains reference-only; nothing copied.

## Alternatives

| Route | What it needs | Evidence | Decision |
|---|---|---|---|
| A. Create Lü Bu's own army with `MODIFY_CHARACTER:create_force` | `default_force_orientation_angle` (nil at runtime) or a guessed angle literal; unverified argument types | doc only; runtime showed the documented helper missing | **Deferred.** Passing a guessed angle is a speculative call. Revisit only with a real local call site from the finder. |
| B. `cm:create_force_with_existing_general` | correct lookup-string shape | runtime: silent no-op with a bare cqi | **Rejected** (V0.2.5). |
| C. 190E helper `spawn_character_create_army(faction, region, template)` | its definition (which engine calls it makes, and whether it reuses an existing character or creates a duplicate) | static call site only; definition not yet read | **Pending evidence.** The finder prints the definition. Not used until then. |
| D. Keep an existing Gao Gan army; add Lü Bu as a retinue general with `MODIFY_MILITARY_FORCE:add_existing_character_as_retinue(cm:modify_character(cqi), true)` | the method present at runtime; a free retinue slot (max 3) | doc ("Deploys the given modifying character into the force"); `cm:modify_character(cqi)` and the move/leader calls are runtime-verified | **Chosen for V0.2.7.** Needs no army creation; army survival is satisfied by an army that already exists; a missing method is detected before any call. |
| E. Introduce Lü Bu later (Gao Gan leads) | none for turn 1 | — | **Fallback built into V0.2.7**: if the join fails, Lü Bu stays leader in court, the settlement is kept and the campaign is playable; joining can be retried in a later increment. |
| F. Another accessible host | a playable 190E faction that is not a vassal and has suitable armies | none gathered; would need startpos inspection | **Not pursued.** No evidence it is simpler; Gao Gan's only blocker to independence is one statically evidenced deal. |

## Independence can run on its own

`diplomacy_manager:apply_automatic_deal_between_factions(gao_gan, yuan_shao, "data_defined_situation_vassal_declares_independence", true)` involves no character or army: the base manager validates, then calls `MODIFY_FACTION:apply_automatic_diplomatic_deal(deal, target, "faction_key:<target>")`; DLC05 uses this deal for Sun Ce against Yuan Shu (static). V0.2.7 runs it first, before Lü Bu is touched, with:
- an optional read-only precheck `QUERY_FACTION:can_apply_automatic_diplomatic_deal(deal, master, "faction_key:<master>")` (doc; if it says false the deal is not attempted);
- a postcondition read back from the engine: `get_vassal_master` must be nil (runtime-verified query) and `is_vassal()` must not be true (doc, optional);
- explicit reporting of whether independence put Gao Gan at war with Yuan Shao.

Known risk: in 3K a vassal declaring independence may start a war with the former master. V0.2.7 records it; the landless gift to Yuan Shao is then refused (recipient at war), so the settlement is kept.

Applicability: the deal row is DLC05-prefixed (`3k_dlc05_automatic_deal_declare_independence`). The project does not bypass entitlement: if the engine rejects the deal, the precheck/return value says so and no workaround is attempted.

## V0.2.7 stage order

independence → war with Dong Zhuo → anchor army (read-only) → Lü Bu leader → Lü Bu (and optionally Gao Shun) join the anchor army → funds → landless. Each stage logs its own result; only the landless gift depends on the others (independence confirmed, anchor army alive, Lü Bu leader and in that army, recipient alive and at peace). Diaochan is deferred: creating her now would interact with MTU's Dong Zhuo incident handler, which needs the retain listener and its own test.
