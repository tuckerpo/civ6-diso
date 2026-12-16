# Runs the mod's rules for every playable leader against the game's own database.
$ErrorActionPreference = 'Stop'

$data = Join-Path ([IO.Path]::GetTempPath()) 'diso_gamedata.lua'
& "$PSScriptRoot\export_gamedata.ps1" -Output $data
$texlua = Get-Command texlua, lua -ErrorAction SilentlyContinue | Select-Object -First 1
& $texlua.Source "$PSScriptRoot\..\tests\leaders.lua" "$PSScriptRoot\..\mod".Replace('\', '/') $data.Replace('\', '/')
exit $LASTEXITCODE
