# Checks the Windows install script against a mock WoW Forever folder.
# Usage (PowerShell): ./scripts/install/tests/test-windows.ps1
# Run by the "Install scripts" workflow; needs network access to GitHub.
$ErrorActionPreference = 'Continue'
$env:ALLSET_NO_PAUSE = '1'
$failures = 0
function Pass($name) { Write-Host "PASS $name" }
function Fail($name) { Write-Host "FAIL $name"; $script:failures++ }

$work = Join-Path ([IO.Path]::GetTempPath()) ("allset-test-" + [Guid]::NewGuid())
# Run the script from an unusual place: a folder with spaces and an apostrophe, and another working directory.
$scripts = Join-Path $work "Holger's Down loads"
$elsewhere = Join-Path $work 'elsewhere'
New-Item -ItemType Directory -Force -Path $scripts, $elsewhere | Out-Null
$installer = Join-Path $scripts 'install.cmd'
Copy-Item -LiteralPath (Join-Path $PSScriptRoot '..\install-allset-windows.cmd') -Destination $installer

function Run {
  Push-Location $elsewhere
  $script:out = (& $installer 2>&1 | Out-String)
  $script:code = $LASTEXITCODE
  Pop-Location
  Write-Host $script:out
}

$env:WOW_DIR = Join-Path $work 'World of Warcraft'
$addons = Join-Path $env:WOW_DIR '_forever_\Interface\AddOns'
$toc = Join-Path $addons 'AllSet\AllSet.toc'
New-Item -ItemType Directory -Force -Path (Join-Path $env:WOW_DIR '_forever_') | Out-Null

Run
if ($code -eq 0 -and $out -match 'Installed AllSet' -and (Test-Path -LiteralPath $toc)) { Pass 'fresh install (AddOns folder created)' } else { Fail 'fresh install' }

# The newest version is the highest number, not the first one GitHub lists (it lists 0.9 before 0.10).
$hdr = @{ 'User-Agent' = 'AllSet-test' }; if ($env:GITHUB_TOKEN) { $hdr['Authorization'] = "Bearer $env:GITHUB_TOKEN" }
$newest = Invoke-RestMethod -Uri 'https://api.github.com/repos/holgua/wow-forever-addon-allset/releases?per_page=100' -Headers $hdr |
  ForEach-Object { $_.tag_name } | Sort-Object { [int]($_ -replace '^(\d+)\..*$', '$1') }, { [int]($_ -replace '^\d+\.(\d+).*$', '$1') } | Select-Object -Last 1
$installed = ((Get-Content -LiteralPath $toc) -match '^## Version: ') -replace '^## Version: ', ''
if ($newest -and "$installed" -eq $newest) { Pass "installs the highest version ($installed)" } else { Fail "installs the highest version (got $installed, newest $newest)" }

Run
if ($code -eq 0 -and $out -match 'already installed and up to date') { Pass 'same version: nothing to do' } else { Fail 'same version' }

(Get-Content -LiteralPath $toc) -replace '^## Version: .*', '## Version: 0.1' | Set-Content -LiteralPath $toc
New-Item -ItemType File -Force -Path (Join-Path $addons 'AllSet\Old.lua') | Out-Null
Run
$leftovers = @(Get-ChildItem -LiteralPath $addons -Force | Where-Object { $_.Name -ne 'AllSet' })
if ($code -eq 0 -and $out -match 'Updated AllSet from 0\.1 to' -and -not (Test-Path -LiteralPath (Join-Path $addons 'AllSet\Old.lua')) -and $leftovers.Count -eq 0) {
  Pass 'older version replaced, no leftovers' } else { Fail 'older version replaced' }

$env:ALLSET_RELEASES_URL = 'http://127.0.0.1:9/'
Run
Remove-Item Env:ALLSET_RELEASES_URL
if ($code -ne 0 -and $out -match "Couldn't reach GitHub" -and (Test-Path -LiteralPath $toc)) { Pass 'offline: clear error, install kept' } else { Fail 'offline' }

# Deny the current user write access to AddOns.
$me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
icacls $addons /deny "${me}:(OI)(CI)(W,D,DC)" | Out-Null
$env:ALLSET_FORCE = '1'
Run
Remove-Item Env:ALLSET_FORCE
icacls $addons /remove:d $me | Out-Null
if ($code -ne 0 -and $out -match 'No permission to write' -and (Test-Path -LiteralPath $toc)) { Pass 'not writable: clear error, install kept' } else { Fail 'not writable' }

$env:WOW_DIR = Join-Path $work 'nothing'
Run
if ($code -ne 0 -and $out -match 'WoW Forever not found') { Pass 'no WoW: clear error' } else { Fail 'no WoW' }

# Only https sources.
$env:WOW_DIR = Join-Path $work 'World of Warcraft'
$env:ALLSET_RELEASES_URL = 'file:///C:/nothing.json'
$env:ALLSET_FORCE = '1'
Run
Remove-Item Env:ALLSET_RELEASES_URL; Remove-Item Env:ALLSET_FORCE
if ($code -ne 0 -and $out -match "Couldn't reach GitHub") { Pass 'non-https release list refused' } else { Fail 'non-https release list' }

# Version choice on saved release lists, in GitHub's order (0.9 before 0.10), with 1.x versions with and
# without a channel, and other files beside the zip.
$dl = 'https://github.com/holgua/wow-forever-addon-allset/releases/download'
function Rel($v) { "{`"tag_name`":`"$v`",`"assets`":[{`"name`":`"release.json`",`"browser_download_url`":`"$dl/$v/release.json`"},{`"name`":`"AllSet-$v-forever.zip`",`"browser_download_url`":`"$dl/$v/AllSet-$v-forever.zip`"}]}" }
function Pick($json) {
  $file = Join-Path $work 'releases.json'; Set-Content -LiteralPath $file -Value $json
  $env:ALLSET_PICK_ONLY = $file; Run; Remove-Item Env:ALLSET_PICK_ONLY
  return $out.Trim()
}
$got = Pick ('[' + ((Rel '0.9-alpha'), (Rel '0.8-alpha'), (Rel '0.12-alpha'), (Rel '0.11-alpha'), (Rel '0.10-alpha') -join ',') + ']')
if ($got -eq "$dl/0.12-alpha/AllSet-0.12-alpha-forever.zip") { Pass 'picks 0.12-alpha over 0.9-alpha' } else { Fail "picks 0.12-alpha over 0.9-alpha (got $got)" }
$got = Pick ('[' + ((Rel '1.9'), (Rel '1.0-beta'), (Rel '0.99-alpha'), (Rel '1.10'), (Rel '1.2-beta') -join ',') + ']')
if ($got -eq "$dl/1.10/AllSet-1.10-forever.zip") { Pass 'picks 1.10 over 1.9 and 0.99-alpha' } else { Fail "picks 1.10 (got $got)" }
$got = Pick '[{"tag_name":"0.1","assets":[]}]'
if (-not $got) { Pass 'no download in the list: picks nothing' } else { Fail "no download in the list (got $got)" }

# Finds WoW in the usual folders on a local drive without WOW_DIR, and asks which one when there are two.
$games = Join-Path $env:SystemDrive '\Games\World of Warcraft'
$root = Join-Path $env:SystemDrive '\World of Warcraft'
if (-not (Test-Path -LiteralPath (Split-Path -Parent $games)) -and -not (Test-Path -LiteralPath $root)) {
  $savedWow = $env:WOW_DIR; Remove-Item Env:WOW_DIR
  New-Item -ItemType Directory -Force -Path (Join-Path $games '_forever_') | Out-Null
  Run
  if ($code -eq 0 -and (Test-Path -LiteralPath (Join-Path $games '_forever_\Interface\AddOns\AllSet\AllSet.toc'))) { Pass 'finds WoW in Games\World of Warcraft' } else { Fail 'finds WoW in Games\World of Warcraft' }
  New-Item -ItemType Directory -Force -Path (Join-Path $root '_forever_') | Out-Null
  Run
  if ($code -ne 0 -and $out -match 'more than one place') { Pass 'two WoW folders: asks which one' } else { Fail 'two WoW folders' }
  Remove-Item -LiteralPath (Split-Path -Parent $games), $root -Recurse -Force
  $env:WOW_DIR = $savedWow
} else {
  Write-Host 'SKIP finding WoW on a local drive (this machine already has those folders)'
}

# Package checks on unpacked folders: the real release passes, tampered ones don't.
$pkg = Join-Path $work 'pkg'
function New-Pkg {
  if (Test-Path -LiteralPath $pkg) { Remove-Item -LiteralPath $pkg -Recurse -Force }
  New-Item -ItemType Directory -Path $pkg | Out-Null
  Copy-Item -LiteralPath (Join-Path $addons 'AllSet') -Destination (Join-Path $pkg 'AllSet') -Recurse
}
function Check { $env:ALLSET_CHECK_ONLY = $pkg; Run; Remove-Item Env:ALLSET_CHECK_ONLY }
New-Pkg; Check
if ($code -eq 0 -and $out -match 'Package OK') { Pass 'package check: real release passes' } else { Fail 'package check: real release' }
New-Pkg; New-Item -ItemType Directory -Path (Join-Path $pkg 'AllSet\Media') -Force | Out-Null; New-Item -ItemType File -Path (Join-Path $pkg 'AllSet\Media\AllSet.tga') -Force | Out-Null; Check
if ($code -eq 0 -and $out -match 'Package OK') { Pass 'package check: Media\AllSet.tga accepted' } else { Fail 'package check: Media\AllSet.tga' }
New-Pkg; New-Item -ItemType SymbolicLink -Path (Join-Path $pkg 'AllSet\Evil.lua') -Target $env:WINDIR | Out-Null; Check
if ($code -ne 0 -and $out -match 'contains a link') { Pass 'package check: link refused' } else { Fail 'package check: link' }
New-Pkg; New-Item -ItemType File -Path (Join-Path $pkg 'AllSet\run.exe') | Out-Null; Check
if ($code -ne 0 -and $out -match 'never ships') { Pass 'package check: unexpected file type refused' } else { Fail 'package check: unexpected file type' }
New-Pkg; New-Item -ItemType File -Path (Join-Path $pkg 'AllSet\.hidden') | Out-Null; Check
if ($code -ne 0 -and $out -match 'hidden file') { Pass 'package check: hidden file refused' } else { Fail 'package check: hidden file' }
New-Pkg; New-Item -ItemType Directory -Path (Join-Path $pkg 'Other') | Out-Null; Check
if ($code -ne 0 -and $out -match 'besides the AllSet folder') { Pass 'package check: extra folder refused' } else { Fail 'package check: extra folder' }

Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "$failures failed"
exit $failures
