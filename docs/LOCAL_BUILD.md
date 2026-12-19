# Gaming-PC build and manual test

Keep the original ThreeKingdoms-ModLab intact. It contains local-only audit indexes, game/mod reference extracts, baseline packs and historical releases. None are required on Claude's computer. RPFM is optional for independent pack inspection, not required by the Python builder. Do not commit its binaries or proprietary data.

Clone and install dependencies as in README.md. In PowerShell, set the local audit root to the existing ModLab directory (replace this example with its actual absolute path):

```powershell
$env:FGLL_LOCAL_DATA = 'C:\path\to\ThreeKingdoms-ModLab'
git pull --ff-only
python tools/build_local.py
```

The build requires `audit/190-expanded/pack-index.json` and `audit/base-indexes/*.pack.json` under that root. Missing evidence fails the build. Refresh indexes locally after game/mod updates using `tools/audit_pack.py`; inspect its CLI help first. Collision checks against cached indexes do not prove the current installation matches them. Historical DB inspection may use `FGLL_SCHEMA_PATH` for a full locally obtained RPFM schema; portable tests use the MIT frontend-only subset.

Output: `release/Flying-General-V0.2.8-candidate-<UTC timestamp>/fgll_190_mvp.pack` and build-report.json (the current candidate, script `script/campaign/mod/zzzz_fgll_190_v028.lua`; earlier assemblies remain in `tools/build_mvp_v024.py` .. `tools/build_mvp_v027.py`). The report adds `paths`, `records_packed`, `records_detail`, `records.failures`/`records.facts`/`records.reused` and `ability_override`.

Before building a candidate that depends on newly documented engine calls, run the read-only finder against the extracted scripts and review its output: `python tools/find_call_shapes.py` (uses `FGLL_LOCAL_DATA`; prints short call lines with root-relative paths, writes nothing). For V0.2.7 the relevant sections are `apply_automatic_deal_between_factions`, `vassal_declares_independence`, `can_apply_automatic_diplomatic_deal`, `is_vassal`, `get_modify_military_force`, `add_existing_character_as_retinue`, `military_force_retinues`, `settlement_gifted_as_if_by_payload`, `increase_treasury` and the `def apply_automatic_deal_between_factions` / `def spawn_character_create_army` excerpts. The output quotes proprietary script lines: review it, keep it local or share only the short call lines needed, and never commit whole functions. Lua 5.1 compilation, indexed payload round-trip and collision checks run; no game launches or deployment occur. Each build gets a new directory. Historical builders are retained for analysis; use the wrapper to avoid overwriting artifacts.

Manual installation: preserve the previously installed custom pack outside the active mods folder, replace only the custom fgll_190_mvp.pack, keep 190 Expanded enabled, and avoid enabling multiple Flying General versions. Use a dedicated new campaign and protect existing saves/cloud state. Select the 190 Gao Gan host. Verify every opening acceptance item in ROADMAP.md and record actual values/screenshots. Do not load an important ongoing campaign. To roll back, restore the preserved custom pack; uninstalling does not guarantee experimental save compatibility.

Local Git must be authenticated to your GitHub account before cloning/pulling/pushing. Never put tokens in repository URLs, scripts or configuration files tracked by Git.

## V0.2.8 (branch feature/sword-for-hire-v028)

Environment: copy `tools/dev_env.example.ps1` to `tools/dev_env.local.ps1` (ignored by Git), fill in the paths and dot-source it each session (`. .\tools\dev_env.local.ps1`). It sets `FGLL_LOCAL_DATA`, `FGLL_GAME_DATA` and the Python with lupa. Ordered work: next_step.md.

The build reads installed packs **read-only** to decide whether the player-facing records can be packed (`tools/records_v028.py`) and, when enabled, to derive the Rage of Lü Bu row (`tools/ability_override.py`). Base packs come from the `pack` paths in `audit/base-indexes/*.pack.json` under `FGLL_LOCAL_DATA`, or from every `*.pack` in `FGLL_GAME_DATA` if that is set (mod and movie packs there are skipped by their header type); 190E from `FGLL_190E_PACK` or `working/190_expanded_all_in_one_epic.pack`. Nothing is written to them, and no proprietary row or text is committed: the derived Rage row exists only inside your local build.

Read-only evidence (review before sharing; short lines only). Run 1 is in `docs/diagnostics/2026-12-19-v028-evidence`. Run 2 sets `FGLL_GAME_DATA` to the game's `data` folder (the one holding `local_en.pack`) so the base English loc is scanned:

```powershell
$env:FGLL_GAME_DATA = '<game install>\data'
python tools/inspect_local_db.py versions
python tools/inspect_local_db.py formats
python tools/inspect_local_db.py ability
python tools/inspect_local_db.py ability --key-contains lu_bu --key-contains rage --limit 12
python tools/inspect_local_db.py ability --key <candidate key>
python tools/inspect_local_db.py stats --contains morale
python tools/inspect_local_db.py eventkeys --contains gao_gan
python tools/find_call_shapes.py --only gao_gan_faction_key,gao_gan_named --max 60
python tools/records_v028.py
```

`ability` searches the names "Rage of", "Rage of Bu", "Lü Bu" and "Lu Bu" and the key fragment `lu_bu` by default; `--text` and `--key-contains` replace those lists. Run 1's other commands (`events`, `factions --keys ...`, the full `find_call_shapes.py`) need not be repeated.

`records_v028.py` prints the gate result without building; `python tools/records_v028.py --text` prints the generated English text. If `formats` reports no loc files, the English loc pack is not among the indexed base packs: set `FGLL_GAME_DATA` to the game's `data` folder and rerun.

Records gate failures are expected on the first run if any assumption is wrong; the build then packs the script only and the campaign stays playable (support pays, offers are logged as `would_offer`). Send the `records.failures` list.

Rage of Lü Bu (+5000 damage and a morale hit): after the `ability` and `stats --contains morale` output, `references/ability_buff_v028.json` is filled (ability key, damage table/row/field and expected before-value, the enemy-only phase, an installed morale precedent phase/stat and the morale value, the exact `accept_scope` list, evidence) by Claude from your output. `python tools/ability_override.py --preview` runs every check except `enabled` and the scope acceptance and prints the planned change and the scope; it packs nothing. You accept the scope and morale value; then `accept_scope` is set to that list and `enabled` to true. The next build reports `ability_override: packed:damage:<field>:<before>-><after>;morale:<stat>:<value>` or the refusal reason.

### Manual checklist (new 190 Gao Gan campaign, play to the start of turn 8)

Collect `lua_mod_log.txt` right after quitting, before relaunching the game (V0.2.7's log had no FGLL lines when collected later). Return every `[FGLL 190 V028]` line (sanitized) and any adjacent Lua error. Items 3, 4, 6, 7 and 9 need `records_packed: true`; without records check the `STORY would_fire` and `PROMPT ... would_offer` lines instead (no contract can be accepted then).

1. Opening (turn 1): independence, war with Dong Zhuo, Lü Bu leader, settlement kept, treasury after the grant. Deploy Lü Bu manually; note the cost and whether it completes.
2. Gao Shun: in the army or court? Diaochan: in court exactly once (check the character list for a second Diaochan anywhere). Letter incident shown?
3. Turn 1 story: "A Spear Without a Master" shown?
4. Status: "Sword for Hire: No Patron" bundle visible in the faction effects?
5. Turns 2–6 while unemployed: treasury before/after each turn; `PAY kind=support amount=700` once per turn, never more than 5 times.
6. Offer dilemma: which turn, which employer, are the two buttons labelled? Press Accept; does "The Price of Red Hare" show the right employer and 1500? `CHOICE` line: which index for the button you pressed?
7. From the next turn: stipend 1500 once per turn (`PAY kind=stipend`), "Silver Before Blood" once; status bundle shows the employer.
8. Save, reload, end turn: treasury rises by one stipend only; no repeated story.
9. Rival offer (every 4 turns) and the review "The Weight of an Oath" (every 5): press "Our service is finished" once in a test; the stipend must stop the next turn.
10. Expenses: the income/upkeep tooltip on turns 1 and 2 (court salaries vs army upkeep) next to the `ECONOMY`/`COURT` lines.
11. Rage of Lü Bu (only if the build report says `packed:`): in a custom or campaign battle, the ability tooltip damage before/after (+5000), enemy morale dropping when it hits (unit card morale or rout), allies unaffected, and cooldown/duration unchanged. Note whether other heroes' abilities changed (they must not).
