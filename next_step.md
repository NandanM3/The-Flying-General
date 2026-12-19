# Next step: continuing development on the gaming PC

Written 2026-12-19, when development moved from a PC without the game to the gaming PC. Read this first. Then read CLAUDE.md, the V0.2.8 sections of HANDOVER.md, docs/KNOWN_ISSUES.md, references/VERIFIED_API.md and docs/NEXT_INCREMENT.md (the governing brief). Update this file when the next step changes.

## Where the mod stands

- Working branch: `feature/sword-for-hire-v028` (the V0.2.8 candidate). `main` has V0.2.8 up to evidence run 1; this branch is ahead of it.
- The last in-game result is still V0.2.7:
  - worked: independence from Yuan Shao, war with Dong Zhuo, Lü Bu as leader, settlement kept;
  - failed: Lü Bu stuck in court (manual deployment accepted instead), gold falling 1,000 then 1,300 a turn, no Diaochan, no FGLL lines in the log when it was collected later.
- V0.2.8 has code for every item of the brief but has only run against mocks (portable suite). It was built once here with the script only (the records checks failed) and has never been played.

| Brief item | V0.2.8 state |
|---|---|
| Playable start, settlement kept, Lü Bu deployed by the player | Done; V0.2.8 version not played |
| Finances | Read-only `ECONOMY`/`COURT` log lines and temporary support (700 a turn, at most 5 turns); no salary changes until the court vs army split is known |
| Mercenary contracts | Script complete (offers, one contract, 1,500 stipend never paid twice after reload, review, termination, switching). The popups exist only if the records checks pass (`records_packed: true`) |
| Diaochan | Move one living instance or create once; pulled back from 190E's Dong Zhuo incident. Not played |
| Rage of Lü Bu | +5,000 damage plus one enemy morale row, guarded and **disabled**; the record is not confirmed yet |
| Five story drafts | Written as dilemmas/incidents; shown only when records are packed |

- Evidence run 1 is in `docs/diagnostics/2026-12-19-v028-evidence`. The checks it failed were design errors on our side and are fixed.
- Evidence run 2 was interrupted and nothing from it was committed. Its notes said the base data has Lü Bu's ability with `splash_attack_damage` 2,500, but its name was not confirmed. Any output files it left in `docs/diagnostics/2026-12-19-v028-evidence-2/` on this PC can be reused.

## Rules that still apply here (CLAUDE.md is authoritative)

- The installed game, the 190E pack, ModLab extracts, Epic files and saves are **read-only**. Read them only through the repository's tools. Never edit, copy into the repository or commit them.
- Commit only short, sanitized findings under `docs/diagnostics/<date>-<topic>/`, each with a README listing commands and exit codes. Allowed:
  - keys, field names, numbers and booleans;
  - ability or effect names of 6 words or fewer;
  - script file names with single call lines.

  Not allowed: tooltips or descriptions, function bodies, whole tables, absolute paths, user or machine names.
- **Never install or deploy automatically.** The agent builds into the ignored `release/` folder and prints the install steps; the user copies the pack and plays.
- Never bypass DLC checks, disable 190E's listeners or relax a safety check to make a gate pass. Never invent DB keys, payloads or engine APIs. Mocked success is not engine evidence.
- Work on feature branches with focused commits, run `python tools/test_portable.py` before every push, and update HANDOVER.md. Use candidate tags only until a manual test is documented.
- Keep the agent's context small. Run 2 ran out of tokens, so send long tool output to a file (`> file.txt`) and read slices of it (`Get-Content -TotalCount 40`, `Select-String`).

## One-time setup

1. `git fetch origin`, then `git switch feature/sword-for-hire-v028` and `git pull`.
2. Copy `tools/dev_env.example.ps1` to `tools/dev_env.local.ps1` (ignored by Git) and fill in the three paths: ModLab, the game's `data` folder, and the Python folder that has lupa.
3. Every session: run `. .\tools\dev_env.local.ps1`, then `python tools/test_portable.py`. Record the run/skip counts. With local data present, fewer tests skip; a local-data test that fails is evidence to investigate, not a test to delete.

## Remaining work, in order

1. **Finish evidence run 2** into `docs/diagnostics/2026-12-19-v028-evidence-2/`. Reuse complete outputs and run the rest:
   - `inspect_local_db.py versions` and `formats`;
   - `ability`, `ability --key-contains lu_bu --key-contains rage --limit 12`, and `ability --key <key>` for at most 3 keys that contain `lu_bu` or link to Lü Bu's unit or skills (including the 2,500 one);
   - `stats --contains morale`;
   - `eventkeys --contains gao_gan` and `--contains lu_bu`;
   - `find_call_shapes.py --only gao_gan_faction_key,gao_gan_named --max 60`.
2. **Build with the base English text scanned:** `python tools/records_v028.py`, then `python tools/build_local.py`. Report `records_packed`, `records.failures`, the `records.facts` and `ability_override`.
   - If records are not packed, fix only real gate-design errors, with tests.
   - When the dilemma check fails, the facts now list the choice shapes of installed reward-free scripted dilemmas; use them to choose a fix.
   - Ask the user before any change that alters what is checked.
3. **Rage of Lü Bu:**
   - Confirm the record is Lü Bu's: its name, plus a link to his unit, skill or effect.
   - Fill `references/ability_buff_v028.json`: key, damage table/match/field/expected before-value, the enemy-only phase, the morale precedent (phase, stat) taken from `stats --contains morale`, the morale value and the evidence.
   - Run `python tools/ability_override.py --preview`. Show the user the ability, the damage before and after (+5,000; if the field is the 2,500 splash value it triples), the morale stat and value, and the scope list.
   - Only on the user's OK: set `accept_scope` to that list and `enabled` to true, rebuild, and confirm `ability_override: packed:`.
4. **Manual test by the user:** install the pack by hand (docs/LOCAL_BUILD.md, "Manual installation"), then play a new 190 Gao Gan campaign to the start of turn 8 using the V0.2.8 checklist in docs/LOCAL_BUILD.md.
   - Right after the user quits, read the `[FGLL 190 V028]` lines from `lua_mod_log.txt` in the game folder (read-only).
   - Commit them, sanitized, under `docs/diagnostics/<date>-v028-runtime/`.
   - Record the results in HANDOVER.md and docs/KNOWN_ISSUES.md.
5. **Fix the earliest failing item** in the brief's order: opening, finances, contract loop, Diaochan, Rage, story events.
6. **Then the user decides:**
   - what to do about Gao Gan's own 190E mechanic and Gao Gan-keyed events (run 2 lists them);
   - court cleanup, once the `ECONOMY`/`COURT` split is known;
   - Lü Bu Momentum, after the contract loop passes manual testing.

   Still deferred: military access, protection, recruitment, replenishment, betrayal consequences, landless start.

## Session start

```powershell
. .\tools\dev_env.local.ps1
```

```powershell
git pull
```

```powershell
python tools/test_portable.py
```
