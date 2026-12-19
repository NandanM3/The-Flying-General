# Current handover — 2026-12-19

## Latest verified status

User's latest V0.2.4 manual test: Lü Bu undeployed/on cooldown; Diaochan absent; inherited Gao Gan court/army and settlements remain; Yuan Shao vassalage remains; Dong Zhuo war active; treasury broken; ending turns works. No subsequent successful manual test is known. Source was migrated without gameplay changes.

V0.2 was the first campaign that launched. V0.2.3 launched with Lü Bu and Diaochan in court, but opening goals were unmet. Launch success is not opening acceptance.

## Implemented but not engine-proven

V0.2.4 composes opening, existing mercenary and Momentum bootstraps. It includes retinue verification guards, removal of an invalid null-interface owning_military_force call, and consolidation of duplicate opening configuration keys. These changes and mocked opening success did not establish a working engine opening. Advanced court cleanup, Gao Gan mechanic suppression and custom Momentum UI remain incomplete.

The duplicate-companion regression was a fixture error: Python dictionaries reached Lua as userdata; the mock expected tables, producing two distinct CQIs with missing identity fields. Fixtures now use lua.table_from; mocks reject malformed identity. Production snapshot deduplicates consistent repeated CQIs only after checking court/character ownership and template consistency. Different living CQIs with the same template remain duplicates. Bootstrap/character_guard safety checks were not weakened.

## Historical artifacts (retained only on gaming PC)

| Candidate | SHA-256 | Evidence |
|---|---|---|
| V0.2 | 5f41d3cc8596fd9cbb69333b36ed57b6176393276597e7b3cb48dac341be73b9 | User confirmed campaign launch; incomplete opening |
| V0.2.3 | 7b2a6913d9df86757d1da57d8dc0df8635ddc6525296c59ee3cf4dd79fd85e32 | Launch/court observed; opening failed |
| V0.2.4 candidate | 40d0dfb6a1d6044cdd0ef1e59a242621b24e293a5c7e7d01ba09ba4464d36fec | Pack/compile checks, 123937 bytes; latest user test failed; installed hash was not independently matched |

Older versioned source/build scripts remain for regression diagnosis. Shared adapters have evolved, so rebuilding an older script may differ from its historical binary. No historical tag claims verification.

## Next task

Find the earliest abort/mis-observation in the actual opening, using a targeted log request and current adapter/bootstrap review. Verify character transfer/deployment/force attachment before cleanup or final settlement transfer. Diagnose treasury independently from war success. Request an exact installed artifact hash and new-campaign test transcript. Do not assume the previous null-interface defect explains every current symptom.

Migration adds only portability wrappers, explicit local-test prerequisites, documentation and CI. See docs/MIGRATION_AUDIT.md for validation results. No game installation, saves or original ModLab files changed.
