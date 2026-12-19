# Persistent project instructions

Read HANDOVER.md, docs/KNOWN_ISSUES.md and references/VERIFIED_API.md first. Build an original Lü Bu 190 campaign for Epic Three Kingdoms + 190 Expanded using accessible Gao Gan as host. You do not have access to the gaming PC, installed game, Epic or proprietary mod extracts.

Immediate priority: a genuinely functional opening, with Lü Bu deployed as faction leader, Diaochan and Gao Shun accompanying him, unnecessary inherited court and armies removed, independence from Yuan Shao, war with Dong Zhuo, zero owned settlements, functional treasury and landless survival. Secure a living, active player army before relinquishing the last settlement. Do not kill or remove required companions during cleanup.

Defer advanced Momentum, patronage, military employment, recurring stipends, patron recruitment/replenishment, betrayal and narrative until the opening passes manual testing.

- Prefer proven compatible techniques. Do not invent engine APIs; request targeted local evidence through docs/REMOTE_DEBUGGING.md. Static source evidence, mocked behavior and actual engine behavior are different.
- Keep modules reusable and engine calls in adapters; avoid unnecessary architecture or rewrites.
- Same CQI repeated is one character; different living CQIs sharing a historical template are duplicates. Ownership contradictions must fail closed.
- Never bypass DLC entitlement checks, globally disable another mod's listeners or silently relax safety checks.
- Respect third-party licences. Public source is not automatically reusable. Keep proprietary scripts/assets, saves, credentials, personal and corporate data out of commits.
- Never automatically deploy, change installed game files, or assume a copied folder isolates saves/cloud state.
- Preserve previous versions. Commit meaningful checkpoints on feature branches. Run portable tests and record skips. Use candidate tags until manual verification is documented.
- Ask for targeted evidence rather than broad game extraction. Keep diagnostics concise and sanitized.

Use README.md for setup and docs/LOCAL_BUILD.md for local packaging. Focus the next change on the earliest failing opening operation; avoid implementing the whole roadmap.
