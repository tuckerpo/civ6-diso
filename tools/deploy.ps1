$ErrorActionPreference = 'Stop'

# The game reloads changed mod files at once, which breaks the running session.
if (Get-Process CivilizationVI* -ErrorAction SilentlyContinue) { throw 'Close Civ VI before deploying.' }

& "$PSScriptRoot\check.ps1"
if ($LASTEXITCODE) { exit 1 }

$source = Join-Path $PSScriptRoot '..\mod' | Resolve-Path
$mods = Join-Path ([Environment]::GetFolderPath('MyDocuments')) "My Games\Sid Meier's Civilization VI\Mods"
$target = Join-Path $mods 'DistrictOptimizer'

if (-not (Test-Path $mods)) { throw "Civ VI mods folder not found: $mods" }

robocopy $source $target /MIR /NJH /NJS /NDL /NP
if ($LASTEXITCODE -ge 8) { throw "robocopy failed with code $LASTEXITCODE" }
Write-Host "Deployed to $target"
exit 0
