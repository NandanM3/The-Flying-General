# The Flying General

Original Lua submod for Total War: Three Kingdoms, Epic edition with 190 Expanded. Gao Gan's accessible faction hosts an original Lü Bu campaign in 190. Official DLC entitlement checks remain intact.

**Development baseline, not a working gameplay release.** V0.2 launched; the latest V0.2.4 manual opening test failed. Read [HANDOVER.md](HANDOVER.md) and [KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md) before changing gameplay. Automated mocks do not validate the engine.

## Portable development

Python 3.12 is the CI target. No game, Epic launcher, RPFM or proprietary data is needed for portable tests.

```sh
python -m venv .venv
# Windows PowerShell: .\.venv\Scripts\Activate.ps1
# Linux/macOS: source .venv/bin/activate
python -m pip install -r tools/requirements-test.txt
python tools/test_portable.py
```

The suite explicitly skips historical artifact and proprietary-data checks when those files are absent. Lua 5.1 is provided by pinned Lupa. Runtime modules remain under `src/systems`, campaign identifiers under `src/campaigns`, and engine calls under `src/adapters`. Previous source versions are retained for diagnosis; they are not promises of exact historical binary reproduction.

Continuing development (on the gaming PC): start with [next_step.md](next_step.md). See [LOCAL_BUILD.md](docs/LOCAL_BUILD.md) for gaming-PC packaging and [REMOTE_DEBUGGING.md](docs/REMOTE_DEBUGGING.md) for engine evidence requests. Build command: `python tools/build_local.py` after local configuration. It creates a uniquely named candidate and never deploys.

## Git workflow

`main` is the reviewed development baseline, not an assertion of in-game success. Create `fix/<topic>` branches, make focused commits and review before merging. Tag candidate checkpoints as `candidate-vX.Y.Z`; reserve `verified-vX.Y.Z` for a documented manual acceptance pass with artifact hash. Preserve prior releases locally. Revert a commit for rollback; never rewrite shared history casually.

This repository begins with a clean export, not the old workspace's history. See [MIGRATION_AUDIT.md](docs/MIGRATION_AUDIT.md). Original project code has no general redistribution licence granted here; the included RPFM schema subset retains its separate MIT notice. Public visibility alone is not a licence.
