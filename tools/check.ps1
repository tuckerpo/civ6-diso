$ErrorActionPreference = 'Stop'

$mod = Join-Path $PSScriptRoot '..\mod' | Resolve-Path
$failures = @()

Get-ChildItem $mod -Recurse -Include *.xml, *.modinfo | ForEach-Object {
    $file = $_
    try { $null = [xml](Get-Content $file.FullName -Raw -Encoding UTF8) }
    catch { $failures += "Malformed XML: $($file.Name) $($_.Exception.Message)" }
}

$info = [xml](Get-Content "$mod\DistrictOptimizer.modinfo" -Raw -Encoding UTF8)
$listed = @($info.Mod.Files.File)
$used = @($info.SelectNodes('/Mod/InGameActions//File | /Mod/FrontEndActions//File | /Mod/LocalizedText/File') | ForEach-Object { $_.InnerText })
$present = @(Get-ChildItem $mod -Recurse -File -Exclude *.modinfo |
    ForEach-Object { $_.FullName.Substring($mod.Path.Length + 1).Replace('\', '/') })

$listed | Where-Object { $_ -cnotin $present } | ForEach-Object { $failures += "Listed but missing: $_" }
$present | Where-Object { $_ -cnotin $listed } | ForEach-Object { $failures += "Present but unlisted: $_" }
$used | Where-Object { $_ -cnotin $listed } | ForEach-Object { $failures += "Used but unlisted: $_" }

$luac = Get-Command texluac, luac -ErrorAction SilentlyContinue | Select-Object -First 1
if ($luac) {
    Get-ChildItem $mod -Recurse -Filter *.lua | ForEach-Object {
        & $luac.Source -p $_.FullName
        if ($LASTEXITCODE) { $failures += "Lua syntax: $($_.Name)" }
    }
} else {
    Write-Warning 'No luac found; skipped Lua syntax check.'
}

$texlua = Get-Command texlua, lua -ErrorAction SilentlyContinue | Select-Object -First 1
if ($texlua) {
    Get-ChildItem "$PSScriptRoot\..\tests" -Filter *_test.lua | ForEach-Object {
        & $texlua.Source $_.FullName $mod.Path.Replace("\", "/")
        if ($LASTEXITCODE) { $failures += "Test failed: $($_.Name)" }
    }
}

if ($failures) { $failures | ForEach-Object { Write-Host $_ -ForegroundColor Red }; exit 1 }
Write-Host "OK: $($present.Count) files checked"
