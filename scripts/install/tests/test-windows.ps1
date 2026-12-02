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

Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "$failures failed"
exit $failures
