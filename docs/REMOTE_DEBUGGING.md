# Remote engine-debugging loop

1. Claude opens a focused branch and requests one concrete question: named adapter operation, expected result, relevant faction/template keys, CQIs/force CQIs, campaign turn and timing. Request only the required function signature/call pattern or DB row identifiers, not whole scripts/packs.
2. Gaming PC pulls the branch, reviews any diagnostic Lua before building, and runs the documented build command. Diagnostics must log observations and null checks without mutating campaign state merely to inspect it. No automatic installation or game execution.
3. User manually installs the candidate and starts a dedicated new 190 campaign. Record build-report hash, enabled mods/order, host faction, turn, leader/companion deployment and force identity, regions, vassal master, war state, treasury before/after opening and next turn, plus any error/abort.
4. Extract only project-tagged FGLL lines and the necessary adjacent error stack from the runtime log. Redact absolute user paths, usernames, account/session identifiers, tokens and unrelated content. Review the resulting text before committing under docs/diagnostics/. Never commit raw logs, saves, extracted scripts or DB dumps. Exact keys and short signatures are preferable to copied proprietary implementations.
5. Return the sanitized observations with commit SHA/artifact hash and a clear manual checklist. Claude distinguishes observed failures from hypotheses, makes the smallest fix and reruns portable tests. Repeat the local engine loop.

No genuine sanitized runtime log was available in the exported allowlist at migration. HANDOVER.md records user-reported runtime findings, not a fabricated log. Future evidence must retain provenance and explicitly state which candidate was installed.
