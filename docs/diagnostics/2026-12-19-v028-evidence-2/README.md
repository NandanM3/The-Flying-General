# V0.2.8 evidence run 2

Date: 2026-12-19
Source commit: 53e2f7999df34b463b9e557baf98050e7796ac78
Feature tip was d8866de (documentation-only successor); branch pinned to requested 53e2f79.
Python: <MODLAB>/tools/lua-env/Scripts/python.exe
FGLL_LOCAL_DATA=<MODLAB>
FGLL_GAME_DATA=<GAME>/data
PYTHONDONTWRITEBYTECODE=1
local_en.pack confirmed present.

## Commands
- `python tools/inspect_local_db.py versions` -> db_versions.txt; exit 0
- `python tools/inspect_local_db.py formats` -> loc_formats.txt; exit 0
- `python tools/inspect_local_db.py ability` -> ability.txt; exit 0
- `python tools/inspect_local_db.py ability --key-contains lu_bu --key-contains rage --limit 12` -> ability_keys.txt; exit 0
- `python tools/inspect_local_db.py stats --contains morale` -> morale_stats.txt; exit 0
- `python tools/inspect_local_db.py eventkeys --contains gao_gan` -> events_gao_gan.txt; exit 0
- `python tools/inspect_local_db.py eventkeys --contains lu_bu` -> events_lu_bu.txt; exit 0
- `python tools/find_call_shapes.py --only gao_gan_faction_key,gao_gan_named --max 60` -> gao_gan_scripts.txt; exit 0
- `python tools/records_v028.py` -> records_gate.json; exit 0
- `python tools/build_local.py` -> build_report.json; exit 0

Hash command: streaming Python hashlib.sha256, 8 MiB chunks, over <MODLAB>/working/190_expanded_all_in_one_epic.pack and the newest candidate produced by this run. Directory listing: <GAME>/data/*.pack (names only; includes any skipped mod/movie packs).

## Base pack names
- audio.pack
- boot.pack
- data.pack
- data_dlc06.pack
- data_mh.pack
- database.pack
- fast.pack
- local_br.pack
- local_cn.pack
- local_cz.pack
- local_en.pack
- local_fr.pack
- local_ge.pack
- local_it.pack
- local_kr.pack
- local_pl.pack
- local_ru.pack
- local_sp.pack
- local_tr.pack
- local_zh.pack
- models.pack
- models2.pack
- movies.pack
- movies2.pack
- movies_dlc06.pack
- movies_mh.pack
- movies_wb.pack
- shaders.pack
- terrain.pack
- terrain2.pack
- terrain3.pack
- terrain4.pack
- terrain5.pack
- variants.pack
- variants_dds.pack
- vegetation.pack

## Redactions
{"paths": 0, "loc": 102, "db_values": 0, "script_lines_removed": 2}
Scripts restricted to single matching non-block lines, file names and line numbers; definitions/bodies omitted. Loc values omitted except short Rage names; lengths refer to inspector output (which may truncate).

Initial name filter selected no candidate. Continuation explicitly inspected 3k_main_ability_rage_of_lu_bu under the revised user instruction; confirmed unit/skill link and English name separately.

No game launch, playtest, deployment, installed-file changes, saves, runtime logs, screenshots or pack copying. Build generated only an ignored release candidate. No commit or push performed.

## Continuation on gaming PC
Source: 44901fd (feature/sword-for-hire-v028). Existing complete evidence from 53e2f79 reused; no gameplay/tool-check changes made here.
Local environment copied from tools/dev_env.example.ps1 into ignored tools/dev_env.local.ps1; git check-ignore and status confirmed exclusion. Python 3.13.9 with existing Lupa.
- `. ./tools/dev_env.local.ps1` -> environment configured; exit 0.
- `python tools/test_portable.py` -> portable_tests.txt; exit 0; 232 run, 215 passed, 17 skipped.
- `python tools/inspect_local_db.py ability --key 3k_main_ability_rage_of_lu_bu` -> ability_3k_main_ability_rage_of_lu_bu.txt; exit 0.
- `python tools/records_v028.py` -> records_gate.json; exit 0 (replaces initial run result).
- `python tools/build_local.py` -> build_report.json; exit 0 (replaces initial run result).
- Targeted Python through repository game_data.open_game_data/decode_loc: exact English unit_abilities_onscreen_name key from local_en.pack, land-unit/effect links and existing morale precedent -> ability_identity.json; exit 0. No tooltip exported.
- `python tools/ability_override.py --preview` -> ability_preview.json; exit 0; preview only, enabled=false, accept_scope empty.

Build: records_packed=true; records.failures=[]; ability_override=disabled:awaiting_ability_evidence. 562 loc files decode; text/db folder and loc v1 confirmed. Dilemma/incident targeting-only precedents and employer factions confirmed. No checks changed.
Proposed buff: splash_attack_damage 2500 to 7500 (+5000), stat_morale/add/-25 on the existing enemy-only 10-second phase. Scope is listed in ability_preview.json. Applies to this ability for AI and player holders; not campaign-player-only. Awaiting explicit user acceptance. No buff included in current candidate.
No commits, pushes, installations, game launches or playtest performed. Full build and existing older candidates stay in ignored release/. No proprietary packs copied.

Additional sanitization: removed 70 non-call script lines; stripped inline comments. Detailed lookup tooltip replaced with length marker. English-name evidence contains only a short name and technical links. All diagnostics scanned for absolute home paths, account names, email patterns and credentials.

## Approved buff build checkpoint

User explicitly approved +5000 damage, -25 morale and AI scope, enabling the exact preview scope, plus commit/push. User separately approved updating only the obsolete disabled-configuration assertion; runtime safety checks unchanged. Ability override now packed:damage:splash_attack_damage:2500->7500;morale:stat_morale:-25.0. Records packed with no failures. Candidate release/Flying-General-V0.2.8-candidate-20261219T182234035065Z/fgll_190_mvp.pack; SHA-256 72e5d73562b24d72d0572a1c7ec9eb67dacfeecadc652e60c18728325c5d7ee0. Not installed or engine-tested. Next: manual new-campaign test to turn 8 and immediate sanitized log collection after quitting.

Final commands: python tools/test_portable.py (rerun after approved test update); python tools/build_local.py (exit 0, approved buff packed). Earlier disabled-preview notes above describe the previous checkpoint.

Final regression rerun exit 0: 232 run, 215 passed, 17 skipped.
