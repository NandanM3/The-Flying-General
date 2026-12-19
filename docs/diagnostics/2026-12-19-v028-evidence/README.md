# V0.2.8 gaming-PC evidence

Date: 2026-12-19
Source commit: f52d4345014ee4c8f2daeff5c143b2b71568200b
Branch: evidence/v028-gaming-pc

Python: <MODLAB>/tools/lua-env/Scripts/python.exe
FGLL_LOCAL_DATA=<MODLAB>
FGLL_GAME_DATA=unset (initial discovery)

Commands and exit codes:
- `python tools/find_call_shapes.py` -> call_shapes.txt; exit 0
- `python tools/inspect_local_db.py versions` -> db_versions.txt; exit 0
- `python tools/inspect_local_db.py formats` -> loc_formats.txt; exit 0
- `python tools/inspect_local_db.py events` -> events.txt; exit 0
- `python tools/inspect_local_db.py factions --keys 3k_main_faction_cao_cao,3k_main_faction_liu_bei,3k_main_faction_sun_jian,3k_main_faction_yuan_shao` -> factions.txt; exit 0
- `python tools/inspect_local_db.py ability` -> ability.txt; exit 0
- `python tools/records_v028.py` -> records_gate.json; exit 0
- `python tools/build_local.py` -> build_report.json; exit 0

SHA-256 computed by streaming hashlib.sha256 over local 190E working pack and newest V028 build; filenames only in hashes.txt. used_mods.txt read from known local locations; pack names in original listed order only.

Redaction counts: {"paths": 0, "text_values": 4, "definition_body_lines": 167, "loc_values": 9}

No game launch, installation or save access. No runtime playtest evidence collected. Generated pack stays in ignored release/. Failed data gates are evidence, not proof of a functional player interface. Awaiting owner review before staging or publishing.

Additional localized DB values replaced with text/EMPTY: 4.
Initial ability search matched Rage of Lu Ji; this is not confirmation of Rage of Lu Bu. Displayed tool strings may be truncated by the inspector, so reported tooltip lengths/numbers cover only printed text. Full original tooltip values were never exported.
