# Clean migration audit — 2026-12-19

Explicit allowlist export into a new repository. No original Git history imported. Original ModLab, installed game/mods and saves remain untouched. The owner explicitly approved public visibility after being informed of the disclosure implications.

| Original category | Decision |
|---|---|
| Original Lua (`src`, 35 files) | Included unchanged, including historical configurations/bootstraps |
| Original Python/Lua tests | Included; explicit prerequisite skips added for local-only checks |
| Python builders, pack reader, DB helper, Lupa manifest | Included; local audit path environment support added |
| Original technical references | Included; static evidence is not engine verification |
| Current status/handover/workflow | Consolidated; latest user manual failure supersedes stale claims |
| MIT RPFM schema | Frontend-table subset only, pinned revision and original licence retained |
| Extracted game/190E scripts, DB data and pack indexes (`audit`, ~48 MB) | Excluded; remain local |
| Baseline and working packs (~25.7 GB combined) | Excluded |
| Vendor tools, virtual environment and exploratory tools (`tools`, ~1.62 GB original) | Excluded except named original builders/readers and manifest |
| Generated build/dist/release outputs | Excluded from Git; historical hashes/status retained in HANDOVER |
| Snapshots (~371 MB), profiles, save-related files, runtime logs | Excluded; inspected archived runtime log contained no FGLL-tagged lines, so no fabricated or unrelated log included |
| Old Git history, personal paths, local agent settings and caches | Excluded |

Original root documents were not blindly copied: stale status claims were replaced with concise current documentation. No third-party game scripts/assets are redistributed. RPFM schema attribution is intentionally preserved; author attribution is not a secret. Public project code has no newly granted open-source licence.

## Validation

- Portable suite: 125 discovered, **108 passed, 17 explicitly skipped**, zero failures. Skips require proprietary local audit data or absent historical binary artifacts. Lua 5.1 via existing Lupa 2.9 environment; no new installation.
- Local build wrapper: Lua compilation, existing local-index collision check and pack index/payload round-trip passed. 123937 bytes; SHA-256 `40d0dfb6a1d6044cdd0ef1e59a242621b24e293a5c7e7d01ba09ba4464d36fec`, matching the previous candidate. Not installed or tested in-game.
- Source Lua files byte-identical to original ModLab at migration.
- Staged allowlist inspected for paths, file sizes, prohibited binaries/extracts, token patterns and personal path/contact strings before upload. No proprietary files or old repository history staged.
- GitHub Actions workflow added for the same portable command; local success is not a claim that hosted CI has run.

## Remaining local dependencies

Current Epic Three Kingdoms + installed 190 Expanded, audited pack indexes and optional full RPFM schema/extracts stay on the gaming PC. CI/Claude need only Python and Lupa. Actual engine debugging still requires manually supplied sanitized evidence; the migration does not repair the failed opening.
