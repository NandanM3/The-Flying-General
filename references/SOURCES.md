# Sources and reuse

## Installed 190 Expanded Epic pack

Exact fingerprint remains in the original local ModLab snapshots/mod-sha256.json. Used as a local technical reference. Extracted content remains in audit/ and is not bundled into the diagnostic pack. No redistribution license assumed.

API evidence includes lib_ironicscriptdata.lua (query model, template identities), ironic_events.lua (startup listeners, diplomacy and faction changes), resource_ze_rong_emb.lua (force list/CQI), and the installed campaign scripts using campaign_name, character_list, faction_leader and first-tick callbacks. These establish observed call shapes, not engine test results.

## RPFM

- Repository: https://github.com/Frodo45127/rpfm
- Release used: v5.3.4, https://github.com/Frodo45127/rpfm/releases/tag/v5.3.4
- License: MIT; the distributed tool retains its bundled notices.
- ZIP SHA-256: a996fe3c5499aac3e36e08968d915ede490c98ec6a7ff02f0870e65d50a2730a, verified against GitHub release digest.
- Format references: rpfm_lib/src/files/pack/pack_versions/pfh5.rs and rpfm_lib/src/files/db/mod.rs.
- Settings reference: rpfm_ipc/src/settings.rs at v5.3.4.
- Independent Python implementations of the documented binary layouts; no Rust source copied into our game pack.
- RPFM executable validation has NOT succeeded because initialization is blocked by its external config path.

## RPFM schemas

- Repository: https://github.com/Frodo45127/rpfm-schemas
- Pinned commit: 342e5aba0b09c0175b0c7c54ae302df97d7a86bf
- Original file: schema_3k.ron. This repository contains only its frontend_factions_tables subset as schema_frontend_3k.ron, preserving MIT attribution. The full schema remains local.
- License: MIT, preserved as rpfm-schemas-LICENSE.
- Used to read selected scalar tables, with exact version matching and full input consumption required.

## Table-fragment precedence reference

- RPFM manual: https://frodo45127.github.io/rpfm/manual/tutorials/datacores.html
- The manual describes fragments merging by row key, first matching row winning, and uses an `@`-prefixed fragment as the high-priority override pattern ahead of `data__`. This is a general Total War reference, not a runtime test of this 3K installation.
- Local 190E evidence independently follows the same convention: `db/factions_tables/@@@ironic_changed_factions` contains changed base-faction keys; the base file is `data__`. V0.1 instead used the lower-priority `fgll_lu_bu_190` name, so its duplicate faction row could lose to base.

## Sect Forge investigation (reference only; no code incorporated)

- Repository: https://github.com/Borderliner/sect-forge
- Inspected revision: `c680252fbc5d11418147fb39b5f99330a3b47cbb` (2026-12-12).
- GitHub reports no detected license (`license: null`) and the repository tree contains no root license file. Do not copy or redistribute its code without permission/license clarification.
- README documents 190 Expanded compatibility, but `src/expanded.rs` locates two specific Steam Workshop packs by IDs `3240150507` and `2875547086`; this is not the installed single Epic all-in-one pack path.
- `src/expanded.rs`/`src/export.rs` demonstrate merging generated faction data into both campaign startpos files from the selected 190E pack, rather than shipping a competing standalone startpos. This is a design reference only; exact Epic pack/version compatibility has not been validated.
- `docs/startpos-crash-log.md` documents startpos-generation crashes with new faction rows and strict template assumptions. No startpos code or faction data was incorporated.

## Total War scripting documentation (reference only)

- Three Kingdoms events & interfaces: https://chadvandy.github.io/tw_modding_resources/3k/scripting_doc.html (generated game documentation hosted by a community member; page footer "Last updated 07/02/21").
- Campaign-manager docs for sibling titles, used only to understand the legacy `create_force_with_existing_general` wrapper contract: https://chadvandy.github.io/tw_modding_resources/WH2/campaign/campaign_manager.html and https://chadvandy.github.io/tw_modding_resources/Troy/campaign/campaign_manager.html.
- Read 2026-12-19. Only method names/signatures are recorded in VERIFIED_API.md; no code copied. Documentation is not runtime evidence.

## Public code search (2026-12-19)

- grep.app (https://grep.app) and Sourcegraph (https://sourcegraph.com) were queried for the 3K identifiers listed in docs/OPENING_ROUTES.md. grep.app returned HTTP 429 for every query; Sourcegraph returned 0 matches with a partial-index warning. No repository found, nothing copied. Result recorded as "not found", not as proof of absence.

## Regionless recruitment reference

- Author: Huoshengyu.
- Page: https://steamcommunity.com/sharedfiles/filedetails/?id=3543193224
- Used only as an investigative lead. No files downloaded or code incorporated.
- The author describes regionless recruitment plus foreign replenishment and confirms intent to work with 190 Expanded. These statements are not runtime verification of this installation.
- Installed DB inspection independently found regionless_recruit entries; see COMPATIBILITY.md.

## Lua tests

- Lupa 2.9 from PyPI, installed only in tools/lua-env with user approval.
- Repository: https://github.com/scoder/lupa (MIT; installed package notices retained).
- Tests run with lupa.lua51, not a later Lua dialect. Mock engine results are clearly separate from actual game tests.
