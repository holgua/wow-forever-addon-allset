# Checks the Windows install script against a mock WoW Forever folder.
# Usage (PowerShell): ./scripts/install/tests/test-windows.ps1
# Run by the "Install scripts" workflow; needs network access to GitHub. On Windows it runs the .cmd as a tester
# double-clicks it. On Linux and macOS (pwsh, 7 Dec 2026: most of the checks run on a Linux machine after every
# release, real Windows only when the scripts change) it runs the script's PowerShell part, which is all of its logic,
# and skips what only Windows has: cmd.exe starting the script, file permissions with icacls and drive letters.
$ErrorActionPreference = 'Continue'
$env:ALLSET_NO_PAUSE = '1'
$failures = 0
$onWindows = [Environment]::OSVersion.Platform -eq 'Win32NT'
function Pass($name) { Write-Host "PASS $name" }
function Fail($name) { Write-Host "FAIL $name"; $script:failures++ }

$work = Join-Path ([IO.Path]::GetTempPath()) ("allset-test-" + [Guid]::NewGuid())
# Run the script from an unusual place: a folder with spaces and an apostrophe, and another working directory.
$scripts = Join-Path $work "Holger's Down loads"
$elsewhere = Join-Path $work 'elsewhere'
New-Item -ItemType Directory -Force -Path $scripts, $elsewhere | Out-Null
$installer = Join-Path $scripts 'install.cmd'
Copy-Item -LiteralPath (Join-Path $PSScriptRoot '..\install-allset-windows.cmd') -Destination $installer
# Automatic updates go into a folder of the test's own, and the Run entry into a file: no run touches this machine's
# registry or starts a watcher.
$env:LOCALAPPDATA = Join-Path $work 'localappdata'
$env:ALLSET_RUN_KEY_FILE = Join-Path $work 'runkey.txt'

function Run {
  Push-Location $elsewhere
  if ($onWindows) { $script:out = (& $installer 2>&1 | Out-String) }
  else {
    # What the batch part does on Windows: run the whole file as PowerShell (its first lines are a comment there).
    $env:ALLSET_SELF = $installer
    $script:out = (& pwsh -NoProfile -Command 'iex ((Get-Content -LiteralPath $env:ALLSET_SELF) -join [Environment]::NewLine)' 2>&1 | Out-String)
  }
  $script:code = $LASTEXITCODE
  Pop-Location
  Write-Host $script:out
}

$env:WOW_DIR = Join-Path $work 'World of Warcraft'
$addons = Join-Path $env:WOW_DIR '_forever_\Interface\AddOns'
$toc = Join-Path $addons 'AllSet\AllSet.toc'
New-Item -ItemType Directory -Force -Path (Join-Path $env:WOW_DIR '_forever_') | Out-Null

# The newest version is the highest version tag, not what GitHub's release list says (it lists 0.9 before 0.10,
# and once left out 0.20-alpha for more than 15 minutes after it was published).
$hdr = @{ 'User-Agent' = 'AllSet-test' }; if ($env:GITHUB_TOKEN) { $hdr['Authorization'] = "Bearer $env:GITHUB_TOKEN" }
# A release whose zip is still uploading doesn't count: the script rightly installs the one before it
# (a merge to main during this run once failed the test with "got 0.57-alpha, newest 0.58-alpha").
$newest = Invoke-RestMethod -Uri 'https://api.github.com/repos/holgua/wow-forever-addon-allset/git/matching-refs/tags' -Headers $hdr |
  ForEach-Object { $_ } | ForEach-Object { $_.ref -replace '^refs/tags/', '' } | Where-Object { $_ -match '^\d+(\.\d+)?(-[a-z]+)?$' } |
  Sort-Object { [int]($_ -replace '^(\d+).*$', '$1') }, { if ($_ -match '^\d+\.(\d+)') { [int]$Matches[1] } else { 0 } },
    { if ($_ -like '*-alpha') { 0 } elseif ($_ -like '*-*') { 1 } else { 2 } } -Descending |
  Select-Object -First 3 |
  Where-Object {
    try { Invoke-WebRequest -Method Head -UseBasicParsing -Headers @{ 'User-Agent' = 'AllSet-test' } `
        -Uri "https://github.com/holgua/wow-forever-addon-allset/releases/download/$_/AllSet-$_-forever.zip" | Out-Null; $true }
    catch { $false }
  } | Select-Object -First 1
if (-not $newest) { Write-Host 'FAIL no release with a zip on GitHub'; exit 1 }

# AllSet and AllSet-Tests come as two zips of one version (8 Dec 2026). The script downloads from a folder laid out
# as the releases (<version>\<zip>): the real AllSet zip, and AllSet-Tests' real zip or, for a version before the
# first one that has it, one built from this checkout under the same version.
$rel = Join-Path $work 'releases'
New-Item -ItemType Directory -Force -Path (Join-Path $rel $newest) | Out-Null
$base = "https://github.com/holgua/wow-forever-addon-allset/releases/download/$newest"
Invoke-WebRequest -UseBasicParsing -Headers @{ 'User-Agent' = 'AllSet-test' } -Uri "$base/AllSet-$newest-forever.zip" `
  -OutFile (Join-Path $rel "$newest\AllSet-$newest-forever.zip")
try {
  Invoke-WebRequest -UseBasicParsing -Headers @{ 'User-Agent' = 'AllSet-test' } -Uri "$base/AllSet-Tests-$newest-forever.zip" `
    -OutFile (Join-Path $rel "$newest\AllSet-Tests-$newest-forever.zip")
} catch {
  $py = if ($onWindows) { 'python' } else { 'python3' }
  & $py (Join-Path $PSScriptRoot '..\..\tests_zip.py') build $newest --out (Join-Path $work 'built') | Out-Null
  Copy-Item -LiteralPath (Join-Path $work "built\AllSet-Tests-$newest-forever.zip") -Destination (Join-Path $rel $newest)
}
if (-not (Test-Path -LiteralPath (Join-Path $rel "$newest\AllSet-Tests-$newest-forever.zip"))) { Write-Host "FAIL AllSet-Tests' zip for $newest"; exit 1 }
$env:ALLSET_DOWNLOAD_DIR = $rel
$testsToc = Join-Path $addons 'AllSet-Tests\AllSet-Tests.toc'

Run
if ($code -eq 0 -and $out -match 'Installed AllSet ' -and $out -match 'Installed AllSet-Tests' -and (Test-Path -LiteralPath $toc) -and (Test-Path -LiteralPath $testsToc)) {
  Pass 'fresh install: both add-ons (AddOns folder created)' } else { Fail 'fresh install' }
$installed = ((Get-Content -LiteralPath $toc) -match '^## Version: ') -replace '^## Version: ', ''
$testsInstalled = ((Get-Content -LiteralPath $testsToc) -match '^## Version: ') -replace '^## Version: ', ''
if ("$testsInstalled" -eq "$installed") { Pass "AllSet-Tests is AllSet's version ($testsInstalled)" } else { Fail "AllSet-Tests' version (got $testsInstalled, AllSet $installed)" }
if ($newest -and "$installed" -eq $newest) { Pass "installs the highest version ($installed)" } else { Fail "installs the highest version (got $installed, newest with a zip $newest)" }

Run
if ($code -eq 0 -and $out -match 'already installed and up to date') { Pass 'same version: nothing to do' } else { Fail 'same version' }
# The same number with another label is the same add-on (a promoted version): nothing to do either
$twin = if ("$installed" -like '*-alpha') { (("$installed" -split '-')[0]) + '-beta' } else { (("$installed" -split '-')[0]) + '-alpha' }
(Get-Content -LiteralPath $toc) -replace '^## Version: .*', "## Version: $twin" | Set-Content -LiteralPath $toc
Run
if ($code -eq 0 -and $out -match "AllSet $twin is already installed and up to date") { Pass "same number, other label ($twin): nothing to do" } else { Fail "same number, other label ($twin)" }

(Get-Content -LiteralPath $toc) -replace '^## Version: .*', '## Version: 0.1' | Set-Content -LiteralPath $toc
New-Item -ItemType File -Force -Path (Join-Path $addons 'AllSet\Old.lua') | Out-Null
Run
$leftovers = @(Get-ChildItem -LiteralPath $addons -Force | Where-Object { $_.Name -cnotmatch '^AllSet(-Tests|_Bosses)?$' })
if ($code -eq 0 -and $out -match 'Updated AllSet from 0\.1 to' -and -not (Test-Path -LiteralPath (Join-Path $addons 'AllSet\Old.lua')) -and $leftovers.Count -eq 0) {
  Pass 'older version replaced, no leftovers' } else { Fail 'older version replaced' }

$env:ALLSET_RELEASES_URL = 'http://127.0.0.1:9/'
Run
Remove-Item Env:ALLSET_RELEASES_URL
# Exit code 3: the watcher tries again when GitHub can't be reached.
if ($code -eq 3 -and $out -match "Couldn't reach GitHub" -and (Test-Path -LiteralPath $toc)) { Pass 'offline: clear error, install kept, exit code 3' } else { Fail "offline (exit code $code)" }

# Deny the current user write access to AddOns.
if ($onWindows -or (& id -u) -ne '0') {
  if ($onWindows) {
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    icacls $addons /deny "${me}:(OI)(CI)(W,D,DC)" | Out-Null
  } else { & chmod a-w $addons }
  $env:ALLSET_FORCE = '1'
  Run
  Remove-Item Env:ALLSET_FORCE
  if ($onWindows) { icacls $addons /remove:d $me | Out-Null } else { & chmod u+w $addons }
  if ($code -ne 0 -and $out -match 'No permission to write' -and (Test-Path -LiteralPath $toc)) { Pass 'not writable: clear error, install kept' } else { Fail 'not writable' }
} else {
  Write-Host 'SKIP not writable (running as root)'
}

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

# Version choice on saved tag lists, in GitHub's order (0.10 before 0.2 before 0.20 before 0.9), with 1.x versions
# with and without a channel, and other tags.
function Tags { '[' + (($args | ForEach-Object { "{`"ref`":`"refs/tags/$_`",`"object`":{`"type`":`"commit`"}}" }) -join ',') + ']' }
function Pick($json) {
  $file = Join-Path $work 'picks.json'; Set-Content -LiteralPath $file -Value $json
  $env:ALLSET_PICK_ONLY = $file; Run; Remove-Item Env:ALLSET_PICK_ONLY
  return (($out.Trim() -split "`r?`n") | Select-Object -First 1)
}
$got = Pick (Tags '0.10-alpha' '0.19-alpha' '0.2-alpha' '0.20-alpha' '0.9-alpha')
if ($got -eq '0.20-alpha') { Pass 'picks 0.20-alpha over 0.19 and 0.9' } else { Fail "picks 0.20-alpha (got $got)" }
$got = Pick (Tags '0.99-alpha' '1.0-beta' '1.10' '1.2-beta' '1.9' 'v2-test' 'nightly')
if ($got -eq '1.10') { Pass 'picks 1.10 over 1.9 and 0.99-alpha' } else { Fail "picks 1.10 (got $got)" }
$got = Pick (Tags 'nightly')
if (-not $got) { Pass 'no version tag: picks nothing' } else { Fail "no version tag (got $got)" }
# Single numbers since 5 Dec 2026 (125-alpha, 140-beta, 150): each newer than every 0.N version before it.
$got = Pick (Tags '0.124-alpha' '0.99-alpha' '125-alpha' '126-beta' '127' '9-alpha' 'nightly')
if ($got -eq '127') { Pass 'picks 127 over 126-beta and 0.124-alpha' } else { Fail "picks 127 (got $got)" }
$got = Pick (Tags '0.124-alpha' '0.125-alpha' '125-alpha')
if ($got -eq '125-alpha') { Pass 'picks 125-alpha over 0.125-alpha' } else { Fail "picks 125-alpha (got $got)" }
# A promoted version keeps its number (Holger, 7 Dec 2026): 198 is newer than 198-beta, which is newer than 198-alpha.
$got = Pick (Tags '197-alpha' '198-alpha' '198-beta')
if ($got -eq '198-beta') { Pass 'picks 198-beta over 198-alpha' } else { Fail "picks 198-beta (got $got)" }
$got = Pick (Tags '198-beta' '198' '198-alpha' '197')
if ($got -eq '198') { Pass 'picks 198 over 198-beta and 198-alpha' } else { Fail "picks 198 (got $got)" }

# A version tagged a moment ago whose download isn't there yet: installs the one before it.
$real = "$installed"
$future = Join-Path $work 'future.json'
Set-Content -LiteralPath $future -Value (Tags '99.0-alpha' '98.0-alpha' $real)
$env:ALLSET_TAGS_FILE = $future; $env:ALLSET_FORCE = '1'
Run
if ($code -eq 0 -and $out -match [regex]::Escape("Downloaded AllSet-$real-forever.zip")) { Pass "newest tag still uploading: installs $real" } else { Fail 'newest tag still uploading' }
Set-Content -LiteralPath $future -Value (Tags '99.0-alpha')
Run
Remove-Item Env:ALLSET_TAGS_FILE; Remove-Item Env:ALLSET_FORCE
if ($code -eq 0 -and $out -match 'stays: no newer version has both of its downloads' -and (Test-Path -LiteralPath $toc)) { Pass 'no download for any tag: says so, install kept' } else { Fail 'no download for any tag' }
$kept = Join-Path $work 'kept'
Move-Item -LiteralPath $addons -Destination $kept; New-Item -ItemType Directory -Path $addons | Out-Null
$env:ALLSET_TAGS_FILE = $future; Run; Remove-Item Env:ALLSET_TAGS_FILE
if ($code -ne 0 -and $out -match "Couldn't find an AllSet download" -and @(Get-ChildItem -LiteralPath $addons -Force).Count -eq 0) {
  Pass 'no download for any tag, nothing installed: clear error' } else { Fail 'no download for any tag, nothing installed' }
Remove-Item -LiteralPath $addons -Recurse -Force; Move-Item -LiteralPath $kept -Destination $addons

# Both or neither: a version whose AllSet-Tests zip isn't up yet is skipped, nothing changes.
New-Item -ItemType Directory -Force -Path (Join-Path $rel '99.0-alpha') | Out-Null
Copy-Item -LiteralPath (Join-Path $rel "$real\AllSet-$real-forever.zip") -Destination (Join-Path $rel '99.0-alpha\AllSet-99.0-alpha-forever.zip')
function Snapshot { (Get-ChildItem -LiteralPath $addons -Recurse -File -Force | Sort-Object FullName | ForEach-Object { $_.FullName + ' ' + (Get-FileHash -LiteralPath $_.FullName).Hash }) -join "`n" }
$before = Snapshot
$env:ALLSET_TAGS_FILE = $future; Run; Remove-Item Env:ALLSET_TAGS_FILE
if ($code -eq 0 -and $out -match [regex]::Escape("AllSet $real stays") -and (Snapshot) -eq $before) { Pass 'second zip missing: nothing changed' } else { Fail 'second zip missing' }
Remove-Item -LiteralPath (Join-Path $rel '99.0-alpha') -Recurse -Force

# AllSet up to date, AllSet-Tests missing: installs it.
Remove-Item -LiteralPath (Join-Path $addons 'AllSet-Tests') -Recurse -Force
Run
if ($code -eq 0 -and $out -notmatch 'already installed and up to date' -and $out -match [regex]::Escape("Installed AllSet-Tests $real") -and (Test-Path -LiteralPath $testsToc)) {
  Pass 'AllSet up to date, AllSet-Tests missing: installs it' } else { Fail 'AllSet up to date, AllSet-Tests missing' }

# The bosses' texts, the second folder of AllSet's zip since 23 Dec 2026 (AllSet_Bosses): installed with the other two, and
# taken away again by a version without it. Zips built here: the real AllSet with this checkout's AllSet_Bosses (99.0-alpha)
# and without it (99.1-alpha).
$repo = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..')).Path
function Version-Of($addon) {
  $t = Join-Path $addons "$addon\$addon.toc"
  if (Test-Path -LiteralPath $t) { ((Get-Content -LiteralPath $t) -match '^## Version: ') -replace '^## Version: ', '' } else { 'none' }
}
function New-Version($version, [switch]$bosses) {
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $dir = Join-Path $work "make-$version"
  [IO.Compression.ZipFile]::ExtractToDirectory((Join-Path $rel "$real\AllSet-$real-forever.zip"), $dir)
  $folder = Join-Path $dir 'AllSet_Bosses'
  if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse -Force }
  if ($bosses) { Copy-Item -LiteralPath (Join-Path $repo 'AllSet_Bosses') -Destination $folder -Recurse }
  foreach ($t in Get-ChildItem -LiteralPath $dir -Recurse -Filter '*.toc') {
    [IO.File]::WriteAllText($t.FullName, ([IO.File]::ReadAllText($t.FullName) -replace '(?m)^## Version: [^\r\n]*', "## Version: $version"))
  }
  New-Item -ItemType Directory -Force -Path (Join-Path $rel $version) | Out-Null
  # Entry by entry: Windows PowerShell's CreateFromDirectory writes "\" into the paths, which the script refuses
  $zip = [IO.Compression.ZipFile]::Open((Join-Path $rel "$version\AllSet-$version-forever.zip"), 'Create')
  foreach ($f in Get-ChildItem -LiteralPath $dir -Recurse -File) {
    $name = $f.FullName.Substring($dir.Length).TrimStart('\', '/').Replace('\', '/')
    [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, $name) | Out-Null
  }
  $zip.Dispose()
  $py = if ($onWindows) { 'python' } else { 'python3' }
  & $py (Join-Path $repo 'scripts/tests_zip.py') build $version --out (Join-Path $work 'built') | Out-Null
  Copy-Item -LiteralPath (Join-Path $work "built\AllSet-Tests-$version-forever.zip") -Destination (Join-Path $rel $version)
}
$one = Join-Path $work 'one.json'
New-Version '99.0-alpha' -bosses; New-Version '99.1-alpha'
'[{"ref":"refs/tags/99.0-alpha"}]' | Set-Content -LiteralPath $one
$env:ALLSET_TAGS_FILE = $one; Run
$left = @(Get-ChildItem -LiteralPath $addons -Force | Where-Object { $_.Name -notin 'AllSet', 'AllSet_Bosses', 'AllSet-Tests' }).Count
if ($code -eq 0 -and (Version-Of 'AllSet') -eq '99.0-alpha' -and (Version-Of 'AllSet_Bosses') -eq '99.0-alpha' -and (Version-Of 'AllSet-Tests') -eq '99.0-alpha' -and
    $left -eq 0 -and (Test-Path -LiteralPath (Join-Path $addons 'AllSet_Bosses\BossTexts.lua'))) {
  Pass "zip with the bosses' texts: all three folders of one version" } else { Fail "zip with the bosses' texts" }
'[{"ref":"refs/tags/99.1-alpha"}]' | Set-Content -LiteralPath $one
Run
if ($code -eq 0 -and (Version-Of 'AllSet') -eq '99.1-alpha' -and (Version-Of 'AllSet-Tests') -eq '99.1-alpha' -and -not (Test-Path -LiteralPath (Join-Path $addons 'AllSet_Bosses'))) {
  Pass 'zip without them: installs, the old folder goes' } else { Fail "zip without the bosses' texts" }
"[{`"ref`":`"refs/tags/$real`"}]" | Set-Content -LiteralPath $one
Run; Remove-Item Env:ALLSET_TAGS_FILE
if ((Version-Of 'AllSet') -ne $real) { Fail "back to $real" }
foreach ($v in '99.0-alpha', '99.1-alpha') { Remove-Item -LiteralPath (Join-Path $rel $v) -Recurse -Force }

# An outdated copy replaces itself with the newest copy and runs it; a copy that isn't a whole script doesn't
# replace it: it stops, links the new one and says how to save it. A current copy carries on.
$original = Join-Path $PSScriptRoot '..\install-allset-windows.cmd'
$newer = Join-Path $work 'newer.cmd'
[IO.File]::WriteAllText($newer, ([IO.File]::ReadAllText($original) -replace '(?m)^(\s*)\$scriptVersion = \d+', '$1$scriptVersion = 999'))
$env:ALLSET_FORCE = '1'
if ($onWindows) {   # the new copy is started with cmd.exe
  $env:ALLSET_LATEST_SCRIPT_FILE = $newer
  Run
  $replaced = [IO.File]::ReadAllText($installer) -match '(?m)^\s*\$scriptVersion = 999'
  $leftovers = @(Get-ChildItem -LiteralPath $scripts -Force | Where-Object { $_.Name -ne 'install.cmd' }).Count
  if ($code -eq 0 -and $out -match 'Updated this install script to its newest copy \(version 999\)' -and $replaced -and $leftovers -eq 0 -and ([regex]::Matches($out, 'Updated this install script')).Count -eq 1) { Pass 'outdated script: replaces itself with the newest copy and runs it, once' } else { Fail 'outdated script: replaces itself' }
  Copy-Item -LiteralPath $original -Destination $installer -Force
  # A version 7 copy (AllSet only) updates itself to this one and installs both add-ons.
  [IO.File]::WriteAllText($installer, ([IO.File]::ReadAllText($original) -replace '(?m)^(\s*)\$scriptVersion = \d+', '$1$scriptVersion = 7'))
  Remove-Item -LiteralPath (Join-Path $addons 'AllSet-Tests') -Recurse -Force
  $env:ALLSET_LATEST_SCRIPT_FILE = (Resolve-Path -LiteralPath $original).Path
  Run
  $same = [IO.File]::ReadAllText($installer) -eq [IO.File]::ReadAllText($original)
  $thisVersion = [regex]::Match([IO.File]::ReadAllText($original), '(?m)^\s*\$scriptVersion = (\d+)').Groups[1].Value
  if ($code -eq 0 -and $out -match "Updated this install script to its newest copy \(version $thisVersion\)" -and $same -and (Test-Path -LiteralPath $testsToc)) {
    Pass 'version 7 copy: updates itself, installs both' } else { Fail 'version 7 copy' }
  Copy-Item -LiteralPath $original -Destination $installer -Force
} else {
  Write-Host 'SKIP outdated script replacing itself (needs cmd.exe)'
}
$stub = Join-Path $work 'stub.cmd'
Set-Content -LiteralPath $stub -Value '  $scriptVersion = 999'
$env:ALLSET_LATEST_SCRIPT_FILE = $stub
Run
Remove-Item Env:ALLSET_FORCE
$kept = [IO.File]::ReadAllText($installer) -eq [IO.File]::ReadAllText($original)
if ($code -ne 0 -and $out -match 'out of date' -and $out -match 'install-allset-windows\.cmd' -and $out -match 'Ctrl\+S' -and $kept -and (Test-Path -LiteralPath $toc)) { Pass 'not a whole script: kept this copy, links the new one and how to save it' } else { Fail 'outdated script, not a whole copy' }
$env:ALLSET_LATEST_SCRIPT_FILE = $installer
Run
Remove-Item Env:ALLSET_LATEST_SCRIPT_FILE
if ($code -eq 0 -and $out -notmatch 'out of date') { Pass 'current script: carries on' } else { Fail 'current script' }

# Finds WoW in the usual folders on a local drive without WOW_DIR, and asks which one when there are two.
if (-not $onWindows) { Write-Host 'SKIP finding WoW on a local drive (no drive letters)' } else {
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
}

# Automatic updates (Holger, 8 Dec 2026): a run by hand leaves a copy of the script, a watcher and a Run entry that
# starts it at sign-in; ALLSET_AUTO=off removes them and is remembered, on brings them back; a run the watcher starts
# leaves them alone.
$autoDir = Join-Path $env:LOCALAPPDATA 'AllSet'
$autoCopy = Join-Path $autoDir 'install-allset-windows.cmd'
$watch = Join-Path $autoDir 'watch.ps1'
$runEntry = $env:ALLSET_RUN_KEY_FILE
Run
$same = (Test-Path -LiteralPath $autoCopy) -and [IO.File]::ReadAllText($autoCopy) -eq [IO.File]::ReadAllText($installer)
if ($code -eq 0 -and $out -match 'Automatic updates are on' -and $same -and (Test-Path -LiteralPath $watch) -and (Test-Path -LiteralPath $runEntry)) {
  Pass 'automatic updates: on after a run by hand, with a copy of the script' } else { Fail 'automatic updates: on after a run by hand' }
$entry = if (Test-Path -LiteralPath $runEntry) { [IO.File]::ReadAllText($runEntry) } else { '' }
if ($entry.StartsWith('conhost.exe --headless powershell.exe ') -and $entry.Contains("-File `"$watch`"")) { Pass 'Run entry: starts the watcher with no window' } else { Fail "Run entry ($entry)" }
$errors = $null
[Management.Automation.Language.Parser]::ParseFile($watch, [ref]$null, [ref]$errors) | Out-Null
$wowLine = "`$wow = '" + $env:WOW_DIR.Replace("'", "''") + "'"
$text = [IO.File]::ReadAllText($watch)
$beforeLoop = $text.Substring(0, [Math]::Max(0, $text.IndexOf('while ($true)')))
$updatesAtStart = @($beforeLoop -split "`r?`n" | Where-Object { $_.Trim() -eq 'Update' }).Count
if ($errors.Count -eq 0 -and ([IO.File]::ReadAllLines($watch) -contains $wowLine) -and $text.Contains('IncludeSubdirectories = $true') -and $updatesAtStart -eq 0) {
  Pass 'watcher: parses, watches WTF and its subfolders for this WoW folder, no update at sign-in' } else { Fail "watcher ($($errors.Count) parse errors)" }

$env:ALLSET_AUTO = 'off'; Run; Remove-Item Env:ALLSET_AUTO
if ($code -eq 0 -and $out -match 'Automatic updates are off' -and $out -notmatch 'Installed AllSet' -and -not (Test-Path -LiteralPath $runEntry) -and
    -not (Test-Path -LiteralPath $autoCopy) -and -not (Test-Path -LiteralPath $watch)) { Pass 'off: removes the copy, the watcher and the Run entry, installs nothing' } else { Fail 'off' }
Run
if ($code -eq 0 -and $out -match 'Automatic updates are off\. To turn them on' -and -not (Test-Path -LiteralPath $runEntry)) { Pass 'off is remembered by the next run' } else { Fail 'off is remembered' }
$env:ALLSET_AUTO = 'on'; Run; Remove-Item Env:ALLSET_AUTO
if ($code -eq 0 -and $out -match 'Automatic updates are on' -and (Test-Path -LiteralPath $runEntry) -and (Test-Path -LiteralPath $watch)) { Pass 'on: turns them on again' } else { Fail 'on' }
$env:ALLSET_AUTO = 'sideways'; Run; Remove-Item Env:ALLSET_AUTO
if ($code -ne 0 -and $out -match 'Unknown ALLSET_AUTO') { Pass 'unknown ALLSET_AUTO: clear error' } else { Fail 'unknown ALLSET_AUTO' }
Remove-Item -LiteralPath $runEntry -Force
# A watcher from a copy before 8 Dec 2026 also updated at sign-in: a run it starts writes today's.
[IO.File]::WriteAllText($watch, "# old`r`nfunction Update { }`r`nUpdate`r`nwhile (`$true) { Update }`r`n")
$env:ALLSET_AUTO_RUN = '1'; Run; Remove-Item Env:ALLSET_AUTO_RUN
$rewritten = [IO.File]::ReadAllText($watch)
if ($rewritten.Contains('IncludeSubdirectories = $true') -and -not $rewritten.StartsWith('# old')) { Pass 'a watcher from an older copy: the next run writes the current one' } else { Fail 'a watcher from an older copy' }
if ($code -eq 0 -and $out -match 'already installed and up to date' -and -not (Test-Path -LiteralPath $runEntry)) { Pass 'a run the watcher starts: installs, leaves the Run entry alone' } else { Fail 'a run the watcher starts' }
$env:ALLSET_AUTO = 'off'; Run; Remove-Item Env:ALLSET_AUTO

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
New-Pkg; New-Item -ItemType SymbolicLink -Path (Join-Path $pkg 'AllSet\Evil.lua') -Target $(if ($onWindows) { $env:WINDIR } else { '/etc' }) | Out-Null; Check
if ($code -ne 0 -and $out -match 'contains a link') { Pass 'package check: link refused' } else { Fail 'package check: link' }
New-Pkg; New-Item -ItemType File -Path (Join-Path $pkg 'AllSet\run.exe') | Out-Null; Check
if ($code -ne 0 -and $out -match 'never ships') { Pass 'package check: unexpected file type refused' } else { Fail 'package check: unexpected file type' }
New-Pkg; New-Item -ItemType File -Path (Join-Path $pkg 'AllSet\.hidden') | Out-Null; Check
if ($code -ne 0 -and $out -match 'hidden file') { Pass 'package check: hidden file refused' } else { Fail 'package check: hidden file' }
New-Pkg; New-Item -ItemType Directory -Path (Join-Path $pkg 'Other') | Out-Null; Check
if ($code -ne 0 -and $out -match 'besides the AllSet folder') { Pass 'package check: extra folder refused' } else { Fail 'package check: extra folder' }
# The bosses' texts beside it: a folder of plain add-on files with its toc, checked like the other
function New-BossPkg { New-Pkg; Copy-Item -LiteralPath (Join-Path $repo 'AllSet_Bosses') -Destination (Join-Path $pkg 'AllSet_Bosses') -Recurse }
New-BossPkg; Check
if ($code -eq 0 -and $out -match 'Package OK') { Pass 'package check: AllSet_Bosses beside AllSet accepted' } else { Fail 'package check: AllSet_Bosses' }
New-BossPkg; New-Item -ItemType File -Path (Join-Path $pkg 'AllSet_Bosses\run.exe') | Out-Null; Check
if ($code -ne 0 -and $out -match 'never ships') { Pass 'package check: unexpected file in AllSet_Bosses refused' } else { Fail 'package check: unexpected file in AllSet_Bosses' }
New-BossPkg; Remove-Item -LiteralPath (Join-Path $pkg 'AllSet_Bosses\AllSet_Bosses.toc'); Check
if ($code -ne 0 -and $out -match "doesn't contain AllSet_Bosses") { Pass 'package check: AllSet_Bosses without its toc refused' } else { Fail 'package check: AllSet_Bosses without its toc' }
# AllSet-Tests' zip: its own folder only
function New-TestsPkg {
  if (Test-Path -LiteralPath $pkg) { Remove-Item -LiteralPath $pkg -Recurse -Force }
  New-Item -ItemType Directory -Path $pkg | Out-Null
  Copy-Item -LiteralPath (Join-Path $addons 'AllSet-Tests') -Destination (Join-Path $pkg 'AllSet-Tests') -Recurse
}
$env:ALLSET_CHECK_NAME = 'AllSet-Tests'
New-TestsPkg; Check
if ($code -eq 0 -and $out -match 'Package OK') { Pass 'package check: AllSet-Tests passes' } else { Fail 'package check: AllSet-Tests' }
New-TestsPkg; Copy-Item -LiteralPath (Join-Path $addons 'AllSet') -Destination (Join-Path $pkg 'AllSet') -Recurse; Check
if ($code -ne 0 -and $out -match 'besides the AllSet-Tests folder') { Pass "package check: AllSet inside AllSet-Tests' zip refused" } else { Fail "package check: AllSet in AllSet-Tests' zip" }
Remove-Item Env:ALLSET_CHECK_NAME

Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "$failures failed"
exit $failures
