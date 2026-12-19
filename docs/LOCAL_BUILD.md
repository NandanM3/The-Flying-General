# Gaming-PC build and manual test

Keep the original ThreeKingdoms-ModLab intact. It contains local-only audit indexes, game/mod reference extracts, baseline packs and historical releases. None are required on Claude's computer. RPFM is optional for independent pack inspection, not required by the Python builder. Do not commit its binaries or proprietary data.

Clone and install dependencies as in README.md. In PowerShell, set the local audit root to the existing ModLab directory (replace this example with its actual absolute path):

```powershell
$env:FGLL_LOCAL_DATA = 'C:\path\to\ThreeKingdoms-ModLab'
git pull --ff-only
python tools/build_local.py
```

The build requires `audit/190-expanded/pack-index.json` and `audit/base-indexes/*.pack.json` under that root. Missing evidence fails the build. Refresh indexes locally after game/mod updates using `tools/audit_pack.py`; inspect its CLI help first. Collision checks against cached indexes do not prove the current installation matches them. Historical DB inspection may use `FGLL_SCHEMA_PATH` for a full locally obtained RPFM schema; portable tests use the MIT frontend-only subset.

Output: `release/Flying-General-V0.2.6-candidate-<UTC timestamp>/fgll_190_mvp.pack` and build-report.json (the current candidate; earlier assemblies remain in `tools/build_mvp_v024.py` / `tools/build_mvp_v025.py`).

Before building a candidate that depends on newly documented engine calls, run the read-only finder against the extracted scripts and review its output: `python tools/find_call_shapes.py` (uses `FGLL_LOCAL_DATA`; prints short call lines with root-relative paths, writes nothing). Lua 5.1 compilation, indexed payload round-trip and collision checks run; no game launches or deployment occur. Each build gets a new directory. Historical builders are retained for analysis; use the wrapper to avoid overwriting artifacts.

Manual installation: preserve the previously installed custom pack outside the active mods folder, replace only the custom fgll_190_mvp.pack, keep 190 Expanded enabled, and avoid enabling multiple Flying General versions. Use a dedicated new campaign and protect existing saves/cloud state. Select the 190 Gao Gan host. Verify every opening acceptance item in ROADMAP.md and record actual values/screenshots. Do not load an important ongoing campaign. To roll back, restore the preserved custom pack; uninstalling does not guarantee experimental save compatibility.

Local Git must be authenticated to your GitHub account before cloning/pulling/pushing. Never put tokens in repository URLs, scripts or configuration files tracked by Git.
