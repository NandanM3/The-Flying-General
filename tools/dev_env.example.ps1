# Local environment for The Flying General on the gaming PC.
#
# Copy this file to tools\dev_env.local.ps1 (ignored by Git), replace the
# placeholder paths, then dot-source it in every new PowerShell session:
#
#     . .\tools\dev_env.local.ps1
#
# The filled copy holds local paths only: never commit it. Everything it
# points at is read-only input for the tools; nothing here installs or
# changes the game.

# Original ModLab: audit\base-indexes, working\190_expanded_all_in_one_epic.pack, extracted scripts.
$env:FGLL_LOCAL_DATA = 'C:\path\to\ModLab'

# Installed Three Kingdoms "data" folder (the one holding data.pack and local_en.pack).
$env:FGLL_GAME_DATA = 'C:\path\to\TotalWarThreeKingdoms\data'

# Only if the 190E pack is not at ModLab\working\190_expanded_all_in_one_epic.pack:
# $env:FGLL_190E_PACK = 'C:\path\to\190_expanded_all_in_one_epic.pack'

# Folder of the Python 3.12 that has lupa 2.9 (tools\requirements-test.txt), e.g. the ModLab's lua-env.
$FgllPythonDir = 'C:\path\to\ModLab\tools\lua-env\Scripts'

if (Test-Path $FgllPythonDir) { $env:Path = $FgllPythonDir + ';' + $env:Path }
else { Write-Warning "Python folder not found: $FgllPythonDir" }
foreach ($name in 'FGLL_LOCAL_DATA', 'FGLL_GAME_DATA') {
    $value = (Get-Item "env:$name").Value
    if (-not (Test-Path $value)) { Write-Warning "$name does not exist: $value" }
}
if (-not (Test-Path (Join-Path $env:FGLL_GAME_DATA 'local_en.pack'))) {
    Write-Warning 'local_en.pack is not in FGLL_GAME_DATA: the base English text will not be scanned'
}
python --version
