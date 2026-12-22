# Tags the current commit as a release: make_release.ps1 1.3.1
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$Version
)
$ErrorActionPreference = 'Stop'
Set-Location "$PSScriptRoot\.."

$tag = "v$Version"
$main = Get-Content 'mod\ui\diso_main.lua' -Raw
if ($main -notmatch 'local VERSION = "([^"]+)"') { throw 'No VERSION found in diso_main.lua.' }
if ($Matches[1] -ne $Version) { throw "diso_main.lua is version $($Matches[1]), not $Version." }
if ((Get-Content 'CHANGELOG.md') -notcontains "## $Version") { throw "CHANGELOG.md has no section for $Version." }
if (git status --porcelain --untracked-files=no) { throw 'Commit your changes before tagging.' }
if (git status --porcelain -- mod) { throw 'There are untracked files in mod.' }
if (git tag --list $tag) { throw "$tag already exists." }

& "$PSScriptRoot\check.ps1"
if ($LASTEXITCODE) { exit 1 }

git tag $tag
if ($LASTEXITCODE) { throw "Could not create $tag." }

Write-Host "Tagged $(git branch --show-current) at $(git rev-parse --short HEAD) as $tag"
Write-Host "Publish it on GitHub with: git push origin $tag"
