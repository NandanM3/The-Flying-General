# Persistent project instructions

Read next_step.md, HANDOVER.md, docs/KNOWN_ISSUES.md and references/VERIFIED_API.md first. Build an original Lü Bu 190 campaign for Epic Three Kingdoms + 190 Expanded using accessible Gao Gan as host.

Development runs on the gaming PC from 2026-12-19 (setup: next_step.md, `tools/dev_env.example.ps1`). There, the installed game, the 190E pack, Epic files, ModLab extracts and saves are read-only inputs: read them only through the repository's tools, never modify them, copy them into the repository or commit them, and commit only short sanitized findings under docs/diagnostics/. The player installs and plays; you build into the ignored release/ folder and never deploy. On a machine without the game, you have no game data: request targeted evidence.

Immediate priority (user direction 2026-12-19, docs/NEXT_INCREMENT.md; supersedes the strict landless-first gate): a playable independent campaign that keeps Gao Gan's settlement, with Lü Bu as faction leader deployed manually by the player. Then, in order: sustainable, explainable finances (court salary vs army upkeep breakdown, no global salary changes, no unlimited grants); a minimal player-accessible employment loop (eligible employer choice, one active contract, once-per-turn stipend, status, termination, switching; no duplicate payment after reload; do not recreate Yuan Shao vassalage); Diaochan restored safely (move one living instance, create only if absent, never duplicate or resurrect); a narrowly scoped Rage of Lü Bu damage buff only after the real record is identified locally; the user's story drafts only where incident/dilemma/loc support is verified. Narrative never pays and never duplicates contract consequences. Protection, access, recruitment and replenishment stay explicitly pending until verified. A landless start remains optional and, if attempted, still requires a living, active player army before relinquishing the last settlement. Do not kill or remove required companions during cleanup.

Defer advanced Momentum, betrayal consequences and patron recruitment/replenishment until the employment loop passes manual testing.

- Prefer proven compatible techniques. Do not invent engine APIs; request targeted local evidence through docs/REMOTE_DEBUGGING.md. Static source evidence, mocked behavior and actual engine behavior are different.
- Keep modules reusable and engine calls in adapters; avoid unnecessary architecture or rewrites.
- Same CQI repeated is one character; different living CQIs sharing a historical template are duplicates. Ownership contradictions must fail closed.
- Never bypass DLC entitlement checks, globally disable another mod's listeners or silently relax safety checks.
- Respect third-party licences. Public source is not automatically reusable. Keep proprietary scripts/assets, saves, credentials, personal and corporate data out of commits.
- Never automatically deploy, change installed game files, or assume a copied folder isolates saves/cloud state.
- Preserve previous versions. Commit meaningful checkpoints on feature branches. Run portable tests and record skips. Use candidate tags until manual verification is documented.
- Ask for targeted evidence rather than broad game extraction. Keep diagnostics concise and sanitized.

Use README.md for setup and docs/LOCAL_BUILD.md for local packaging. Focus the next change on the earliest failing operation in the current priority list; avoid implementing the whole roadmap.
