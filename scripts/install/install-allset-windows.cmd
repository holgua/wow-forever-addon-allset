<# : Windows batch part: runs the PowerShell part below. Double-click this file to run it.
@echo off
set "ALLSET_SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex ((Get-Content -LiteralPath $env:ALLSET_SELF) -join [Environment]::NewLine)"
set code=%errorlevel%
if not defined ALLSET_NO_PAUSE pause
exit /b %code%
#>
# Downloads the newest AllSet version (alphas included) from GitHub Releases and installs it
# into WoW Forever's AddOns folder on Windows, replacing any older copy.
# It looks where Battle.net recorded WoW, then in the usual folders on every local drive.
# If WoW is installed somewhere unusual, set WOW_DIR to the "World of Warcraft" folder first:
#   set WOW_DIR=D:\Games\World of Warcraft
# ALLSET_FORCE=1 reinstalls even when the newest version is already installed.
# It also turns on automatic updates (a watcher started at sign-in): set ALLSET_AUTO=off first to turn them off, on to turn them on.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$repo = 'holgua/wow-forever-addon-allset'
$noPermission = 'Right-click the script and choose "Run as administrator", or check the folder''s permissions.'

function Fail($message) { throw $message }

# The only place a download may come from: this repository's GitHub Releases, AllSet's zip or AllSet-Tests'.
$downloadUrlPattern = '^https://github\.com/holgua/wow-forever-addon-allset/releases/download/[0-9A-Za-z._-]+/AllSet(-Tests)?-[0-9A-Za-z._-]+-forever\.zip$'
$allowedFile = '^(.+\.(lua|toc|xml|tga|blp|ttf|ogg|mp3|txt|md)|LICENSE)$'

# The folders add-on $addon's zip may hold: its own, and in AllSet's AllSet_Bosses (the bosses' texts, which the game loads
# when needed; since 23 Dec 2026, a version before has none).
function Get-ZipFolders($addon) { if ($addon -eq 'AllSet') { @('AllSet', 'AllSet_Bosses') } else { @($addon) } }

# What an unpacked download may contain: the add-on's folders ($addon: AllSet or AllSet-Tests), with plain add-on
# files. No links, no hidden files, nothing a computer would run outside the game.
function Test-Package($dir, $addon = 'AllSet') {
  $folders = @(Get-ZipFolders $addon)
  if (-not (Test-Path -LiteralPath (Join-Path $dir "$addon\$addon.toc"))) { Fail "The download doesn't contain $addon\$addon.toc. Nothing was changed." }
  foreach ($e in Get-ChildItem -LiteralPath $dir -Force) {
    if ($folders -cnotcontains $e.Name) { Fail "The download contains something besides the $addon folder ($($e.Name)). Nothing was changed." }
    if (-not (Test-Path -LiteralPath (Join-Path $e.FullName "$($e.Name).toc"))) { Fail "The download doesn't contain $($e.Name)\$($e.Name).toc. Nothing was changed." }
  }
  foreach ($e in Get-ChildItem -LiteralPath $dir -Recurse -Force) {
    $rel = $e.FullName.Substring($dir.Length).TrimStart('\')
    if ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) { Fail "The download contains a link ($rel). Nothing was changed." }
    if ($e.Name.StartsWith('.')) { Fail "The download contains a hidden file ($rel). Nothing was changed." }
    if (-not $e.PSIsContainer -and $e.Name -notmatch $allowedFile) { Fail "The download contains a file AllSet never ships ($rel). Nothing was changed." }
  }
}

# The repository's version tags, highest first: 126, 125-beta, 124-alpha, 0.12-alpha, 0.9-alpha
# (one number since 5 Dec 2026, 0.N-alpha before; a single number is newer than every 0.N). One number is one add-on
# (Holger, 7 Dec 2026: a tested alpha is promoted under its number), ordered 198, 198-beta, 198-alpha.
# Tags, not GitHub's release list: the list once left out 0.20-alpha for more than 15 minutes after it was published.
$versionTag = '^refs/tags/((\d+)(?:\.(\d+))?(-[0-9A-Za-z]+)?)$'
function Get-Versions($refs) {
  @($refs | ForEach-Object { $_ } | Where-Object { $_.ref -cmatch $versionTag } | ForEach-Object {
      $label = $_.ref -creplace $versionTag, '$4'
      [pscustomobject]@{ Version = $_.ref -creplace $versionTag, '$1'; Major = [int]($_.ref -creplace $versionTag, '$2'); Minor = [int]($_.ref -creplace $versionTag, '$3')
        Rank = $(if ($label -ceq '-alpha') { 0 } elseif ($label) { 1 } else { 2 }) } } |
    Sort-Object -Descending -Property Major, Minor, Rank | ForEach-Object { $_.Version })
}

function Read-TocVersion($toc) {
  $m = Select-String -LiteralPath $toc -Pattern '^## Version:\s*(.+)$' | Select-Object -First 1
  if ($m) { return $m.Matches[0].Groups[1].Value.Trim() } else { return 'unknown version' }
}

try {
  # Used by the tests in tests\: check an unpacked folder, or sort a saved tag list, and stop.
  if ($env:ALLSET_CHECK_ONLY) { Test-Package $env:ALLSET_CHECK_ONLY $(if ($env:ALLSET_CHECK_NAME) { $env:ALLSET_CHECK_NAME } else { 'AllSet' }); Write-Host 'Package OK'; exit 0 }
  if ($env:ALLSET_PICK_ONLY) {
    $saved = Get-Content -LiteralPath $env:ALLSET_PICK_ONLY -Raw | ConvertFrom-Json
    Get-Versions $saved | ForEach-Object { Write-Host $_ }; exit 0
  }

  # This copy's version. Raise it with every change to how the script works: an older copy then replaces itself with
  # the newest copy from main and runs that (Holger, 5 Dec 2026: testers shouldn't have to download it again). It does
  # so only for a whole copy of this script (the same batch part, byte for byte, and its own address) and only once a
  # run; where it can't, it stops, changes nothing and says how to download the new one.
  $scriptVersion = 9
  $scriptUrl = 'https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-windows.cmd'
  $latestScript = ''
  if ($env:ALLSET_LATEST_SCRIPT_FILE) { $latestScript = Get-Content -LiteralPath $env:ALLSET_LATEST_SCRIPT_FILE -Raw }   # the tests use a saved copy
  else {
    try { $latestScript = (Invoke-WebRequest -Uri $scriptUrl -UseBasicParsing -Headers @{ 'User-Agent' = 'AllSet-installer' } -TimeoutSec 20).Content } catch { }
  }
  if ("$latestScript" -match '(?m)^\s*\$scriptVersion = (\d+)\s*$' -and [int]$Matches[1] -gt $scriptVersion) {
    $latestVersion = $Matches[1]
    $self = $env:ALLSET_SELF
    if (-not $env:ALLSET_UPDATED -and $self -and (Test-Path -LiteralPath $self) -and $latestScript.Length -lt 200000 -and
        $latestScript.Contains("`$scriptUrl = '$scriptUrl'")) {
      # cmd.exe goes on reading this file after PowerShell returns, at the same byte offset: only a copy whose batch
      # part (up to "#>") is the same, byte for byte, may replace it.
      $own = [IO.File]::ReadAllText($self)
      $batch = $own.Substring(0, $own.IndexOf('#>') + 2)
      if ($own.IndexOf('#>') -gt 0 -and $latestScript.StartsWith($batch, [StringComparison]::Ordinal)) {
        $newCopy = "$self.new"
        try {
          [IO.File]::WriteAllText($newCopy, $latestScript)
          Move-Item -LiteralPath $newCopy -Destination $self -Force
          Write-Host "Updated this install script to its newest copy (version $latestVersion); running that now."
          $env:ALLSET_UPDATED = '1'; $env:ALLSET_NO_PAUSE = '1'
          $p = Start-Process -FilePath $env:ComSpec -ArgumentList '/c', "`"`"$self`"`"" -NoNewWindow -Wait -PassThru
          exit $p.ExitCode
        } catch {
          Remove-Item -LiteralPath $newCopy -Force -ErrorAction SilentlyContinue
        }
      }
    }
    Fail "This copy of the install script is out of date. Nothing was changed. Download the new one and run that instead: $scriptUrl - open that link in the browser, press Ctrl+S, save it as install-allset-windows.cmd (not .txt) in place of this copy, then double-click it as before."
  }

  # Automatic updates (Holger, 8 Dec 2026: "make it so that /reload is the thing that triggers an update. no worries,
  # if we lag one version behind"): after a tester runs this script once, a copy of it runs by itself a minute after the
  # game saves its settings (/reload, logout, quit), and the next /reload loads what it installed. No run at sign-in
  # (until 8 Dec 2026). Task Scheduler can't start a task on a file change, so a small watcher starts at sign-in (the user's Run key, no admin rights) and sleeps
  # until the game writes into WTF. "set ALLSET_AUTO=off" before running the script turns it off and remembers that;
  # "set ALLSET_AUTO=on" turns it on again.
  $autoDir = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'AllSet' } else { $null }
  $autoOff = if ($autoDir) { Join-Path $autoDir 'automatic-updates-off' } else { $null }
  $runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
  $runName = 'AllSet update'
  $onWindows = [Environment]::OSVersion.Platform -eq 'Win32NT' -and -not $env:ALLSET_RUN_KEY_FILE   # the tests write the Run entry to a file
  function Stop-Watcher {
    if (-not $onWindows) { return }
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
      Where-Object { $_.CommandLine -like '*\AllSet\watch.ps1*' } |
      ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  }
  function Set-RunEntry($value) {
    if ($env:ALLSET_RUN_KEY_FILE) {
      if ($value) { [IO.File]::WriteAllText($env:ALLSET_RUN_KEY_FILE, $value) } else { Remove-Item -LiteralPath $env:ALLSET_RUN_KEY_FILE -Force -ErrorAction SilentlyContinue }
    } elseif ($value) { New-ItemProperty -Path $runKey -Name $runName -Value $value -PropertyType String -Force | Out-Null }
    else { Remove-ItemProperty -Path $runKey -Name $runName -ErrorAction SilentlyContinue }
  }
  if ($env:ALLSET_AUTO -and $env:ALLSET_AUTO -notin 'on', 'off') { Fail "Unknown ALLSET_AUTO=$($env:ALLSET_AUTO). Use on or off (automatic updates)." }
  if ($env:ALLSET_AUTO -eq 'off' -and $autoDir) {
    Set-RunEntry $null
    Stop-Watcher
    New-Item -ItemType Directory -Path $autoDir -Force | Out-Null
    foreach ($f in 'install-allset-windows.cmd', 'watch.ps1') { Remove-Item -LiteralPath (Join-Path $autoDir $f) -Force -ErrorAction SilentlyContinue }
    [IO.File]::WriteAllText($autoOff, 'off')
    Write-Host 'Automatic updates are off. To turn them on again: set ALLSET_AUTO=on, then run this script from the same window.'
    exit 0
  }
  if ($env:ALLSET_AUTO -eq 'on' -and $autoOff) { Remove-Item -LiteralPath $autoOff -Force -ErrorAction SilentlyContinue }

  # The watcher. It runs the copy of this script in the same folder a minute after a change (the game may still be
  # saving or loading a /reload), trying again twice when GitHub
  # can't be reached (exit code 3). Changes while it waits or installs are covered by that run.
  $watcherTemplate = @'
# Written by AllSet's install script: updates AllSet after WoW Forever saves its settings (/reload, logout, quit).
# Turn off: in a Command Prompt, set ALLSET_AUTO=off, then run the install script.
$ErrorActionPreference = 'Continue'
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$wow = '@WOW_DIR@'
$log = Join-Path $dir 'update.log'
$single = New-Object Threading.Mutex($false, 'Local\AllSetUpdateWatcher')
try { $first = $single.WaitOne(0) } catch [Threading.AbandonedMutexException] { $first = $true }   # an older watcher was stopped
if (-not $first) { exit }
function Update {
  if ((Test-Path -LiteralPath $log) -and (Get-Item -LiteralPath $log).Length -gt 1MB) { Remove-Item -LiteralPath $log -Force }
  $env:ALLSET_AUTO_RUN = '1'; $env:ALLSET_NO_PAUSE = '1'; $env:WOW_DIR = $wow
  foreach ($try in 1, 2, 3) {
    Start-Sleep -Seconds 60
    Add-Content -LiteralPath $log -Encoding UTF8 -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm') + ' Checking for a new AllSet version')
    & $env:ComSpec /c "`"`"$(Join-Path $dir 'install-allset-windows.cmd')`"`"" 2>&1 | Out-File -LiteralPath $log -Append -Encoding UTF8
    if ($LASTEXITCODE -ne 3) { break }
  }
}
$wtf = Join-Path $wow '_forever_\WTF'
New-Item -ItemType Directory -Path $wtf -Force | Out-Null
$watcher = New-Object IO.FileSystemWatcher $wtf, '*.lua'
$watcher.IncludeSubdirectories = $true
while ($true) {
  $null = $watcher.WaitForChanged([IO.WatcherChangeTypes]::All)
  Update
}
'@

  # Writes the copy, the watcher and the Run entry, and starts the watcher. Run at the end of a run by hand; a run the
  # watcher started leaves them as they are.
  function Write-Watcher($watch, $wowDir) {
    [IO.File]::WriteAllText($watch, $watcherTemplate.Replace('@WOW_DIR@', $wowDir.Replace("'", "''")))
  }
  function Enable-AutoUpdate($wowDir) {
    if (-not $autoDir) { return }
    if ($env:ALLSET_AUTO_RUN) {
      # A watcher from a copy before 8 Dec 2026 also updated at sign-in: write today's for the next sign-in (Holger:
      # "will you clean that up?"). This copy has replaced the old one, so testers need to do nothing.
      $watch = Join-Path $autoDir 'watch.ps1'
      if (Test-Path -LiteralPath $watch) { try { Write-Watcher $watch $wowDir } catch { } }
      return
    }
    if (Test-Path -LiteralPath $autoOff) { Write-Host 'Automatic updates are off. To turn them on: set ALLSET_AUTO=on, then run this script from the same window.'; return }
    $self = $env:ALLSET_SELF
    if (-not $self -or -not (Test-Path -LiteralPath $self)) { return }
    try {
      New-Item -ItemType Directory -Path $autoDir -Force | Out-Null
      $copy = Join-Path $autoDir 'install-allset-windows.cmd'
      if ([IO.Path]::GetFullPath($self) -ne [IO.Path]::GetFullPath($copy)) { Copy-Item -LiteralPath $self -Destination $copy -Force }
      $watch = Join-Path $autoDir 'watch.ps1'
      Write-Watcher $watch $wowDir
      # conhost --headless: no window, and not Windows Terminal, which would open one.
      $command = "conhost.exe --headless powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$watch`""
      Set-RunEntry $command
      Stop-Watcher
      if ($onWindows) {
        Start-Process -FilePath 'conhost.exe' -ArgumentList '--headless', 'powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$watch`"" -WindowStyle Hidden
      }
      Write-Host 'Automatic updates are on: a minute after you type /reload or log out of WoW, AllSet updates itself; your next /reload loads the new version. To turn them off: set ALLSET_AUTO=off, then run this script from the same window.'
    } catch {
      Write-Host "Note: Couldn't turn on automatic updates ($($_.Exception.Message)). Run this script again for each new version."
    }
  }

  $wowDir = $env:WOW_DIR
  if (-not $wowDir) {
    # Battle.net records the install folder, for example C:\Program Files (x86)\World of Warcraft\_retail_\
    foreach ($key in 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft',
                     'HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft') {
      $p = (Get-ItemProperty -Path $key -ErrorAction SilentlyContinue).InstallPath
      if ($p) {
        $p = $p.TrimEnd('\')
        foreach ($c in (Split-Path -Parent $p), $p) {
          if ($c -and (Test-Path -LiteralPath (Join-Path $c '_forever_'))) { $wowDir = $c; break }
        }
        if ($wowDir) { break }
      }
    }
  }
  if (-not $wowDir) {
    # The usual folders on every local drive.
    $found = @()
    foreach ($drive in [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady }) {
      foreach ($sub in 'Program Files (x86)\World of Warcraft', 'Program Files\World of Warcraft', 'World of Warcraft',
                       'Games\World of Warcraft', 'Battle.net\World of Warcraft', 'Blizzard\World of Warcraft') {
        $c = Join-Path $drive.RootDirectory.FullName $sub
        if (Test-Path -LiteralPath (Join-Path $c '_forever_')) { $found += $c }
      }
    }
    if ($found.Count -gt 1) {
      Fail ("Found WoW Forever in more than one place: " + ($found -join ', ') + ". Pick one with WOW_DIR, for example: set WOW_DIR=$($found[0])")
    }
    if ($found.Count -eq 1) { $wowDir = $found[0] }
  }
  if (-not $wowDir -or -not (Test-Path -LiteralPath (Join-Path $wowDir '_forever_'))) {
    Fail "WoW Forever not found. Set WOW_DIR to your World of Warcraft folder, for example: set WOW_DIR=D:\Games\World of Warcraft"
  }
  $addons = Join-Path $wowDir '_forever_\Interface\AddOns'
  $target = Join-Path $addons 'AllSet'
  Write-Host "WoW Forever: $(Join-Path $wowDir '_forever_')"

  # Can we write there? Check before downloading anything.
  try {
    New-Item -ItemType Directory -Path $addons -Force | Out-Null
    $probe = Join-Path $addons ".allset-write-test.$PID"
    [IO.File]::WriteAllText($probe, 'test')
    Remove-Item -LiteralPath $probe -Force
  } catch {
    Fail "No permission to write to $addons. $noPermission"
  }

  $oldVersion = $null
  if (Test-Path -LiteralPath (Join-Path $target 'AllSet.toc')) { $oldVersion = Read-TocVersion (Join-Path $target 'AllSet.toc') }
  elseif (Test-Path -LiteralPath $target) { $oldVersion = 'damaged copy' }
  $testsVersion = $null
  $testsToc = Join-Path $addons 'AllSet-Tests\AllSet-Tests.toc'
  if (Test-Path -LiteralPath $testsToc) { $testsVersion = Read-TocVersion $testsToc }

  if (Get-Process -Name 'Wow*' -ErrorAction SilentlyContinue) {
    Write-Host 'Note: WoW is running. After installing, type /reload in game (or log out and back in).'
  }

  # Every version tag of this repository: one request, test versions included.
  $officialApi = "https://api.github.com/repos/$repo/git/matching-refs/tags"
  $tagsUrl = if ($env:ALLSET_RELEASES_URL) { $env:ALLSET_RELEASES_URL } else { $officialApi }   # the tests point this at a dead address
  $headers = @{ 'User-Agent' = 'AllSet-installer' }
  # Only GitHub's own test machines send a token, and only to GitHub; a token in a tester's environment is never used.
  if ($env:GITHUB_ACTIONS -eq 'true' -and $env:GITHUB_TOKEN -and $tagsUrl -eq $officialApi) { $headers['Authorization'] = "Bearer $env:GITHUB_TOKEN" }
  if ($env:ALLSET_TAGS_FILE) {
    # The tests read a saved tag list instead; downloads still come only from this repository.
    $refs = Get-Content -LiteralPath $env:ALLSET_TAGS_FILE -Raw | ConvertFrom-Json
  } else {
    try {
      if ($tagsUrl -notmatch '^https://') { throw 'not https' }
      $refs = Invoke-RestMethod -Uri $tagsUrl -Headers $headers -TimeoutSec 30
    } catch {
      $status = 0
      if ($_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
      if ($status -eq 403 -or $status -eq 429) { Fail "GitHub is refusing to answer for now: too many requests from your network in the last hour. Try again later." }
      if ($status) { Fail "GitHub answered with an error (HTTP $status) when asked for the newest version. Try again later." }
      $script:offline = $true
      Fail "Couldn't reach GitHub to look for the newest version. Check your internet connection and try again."
    }
  }
  $versions = @(Get-Versions $refs | Select-Object -First 5)
  if ($versions.Count -eq 0) { Fail "Couldn't find an AllSet version on GitHub." }

  # Both add-ons of one version, every run (8 Dec 2026): AllSet and AllSet-Tests, the self test's add-on for testers.
  # Each of their folders is staged next to the old copy, then all are swapped in, so a failure never leaves a part installed.
  $addonNames = @('AllSet', 'AllSet_Bosses', 'AllSet-Tests')
  $tmp = Join-Path ([IO.Path]::GetTempPath()) ("allset-" + [Guid]::NewGuid())
  $upToDate = $false
  $stays = $false
  New-Item -ItemType Directory -Path $tmp | Out-Null
  # The zip of add-on $addon of version $v into $tmp: $true, or $false when it isn't there (404)
  function Get-Zip($addon, $v) {
    $url = "https://github.com/$repo/releases/download/$v/$addon-$v-forever.zip"
    if ($url -cnotmatch $downloadUrlPattern) { Fail "Refusing to download from an unexpected address: $url" }
    $zip = Join-Path $tmp "$addon.zip"
    if ($env:ALLSET_DOWNLOAD_DIR) {
      # The tests only: a folder laid out as this repository's releases (<version>\<zip>), for a version whose zips
      # aren't on GitHub (AllSet-Tests' before its first release). The address was checked above; a tester never sets it.
      $f = Join-Path $env:ALLSET_DOWNLOAD_DIR (Join-Path $v "$addon-$v-forever.zip")
      if (Test-Path -LiteralPath $f) { Copy-Item -LiteralPath $f -Destination $zip -Force; return $true }
      return $false
    }
    try {
      Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing -Headers @{ 'User-Agent' = 'AllSet-installer' } -TimeoutSec 120
      return $true
    } catch {
      $status = 0
      if ($_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
      if ($status -eq 404) { return $false }
      if ($status) { Fail "The download failed (HTTP $status). Try again later. Nothing was changed." }
      Fail "The download failed. Check your internet connection and try again. Nothing was changed."
    }
  }
  # Unpacks add-on $addon's zip into $tmp\$addon and checks it; returns the folder that holds its folders
  function Expand-Zip($addon) {
    $zip = Join-Path $tmp "$addon.zip"
    if ((Get-Item -LiteralPath $zip).Length -gt 20000000) { Fail "The download is unexpectedly large. Nothing was changed." }
    # .NET directly rather than Expand-Archive, which breaks when started from PowerShell 7
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    # Look inside before unpacking: only paths under its own folders, no "..".
    $folders = @(Get-ZipFolders $addon)
    try { $archive = [IO.Compression.ZipFile]::OpenRead($zip) } catch { Fail "The download is damaged. Try again. Nothing was changed." }
    try {
      foreach ($entry in $archive.Entries) {
        $name = $entry.FullName
        if (-not $name.Contains('/') -or $folders -cnotcontains ($name -split '/')[0]) { Fail "The download contains something outside the $addon folder ($name). Nothing was changed." }
        if ($name.Contains('..') -or $name.Contains('\') -or $name.Contains(':')) { Fail "The download contains an unsafe path ($name). Nothing was changed." }
      }
    } finally { $archive.Dispose() }
    $out = Join-Path $tmp $addon
    try { [IO.Compression.ZipFile]::ExtractToDirectory($zip, $out) } catch { Fail "The download is damaged. Try again. Nothing was changed." }
    Test-Package $out $addon
    return $out
  }
  $swapped = @()
  # A failed swap puts every old copy back (all or none)
  function Undo-Swap {
    foreach ($b in $script:swapped) { Remove-Item -LiteralPath (Join-Path $addons $b) -Recurse -Force -ErrorAction SilentlyContinue }
    foreach ($b in $addonNames) {
      $old = Join-Path $addons ".$b-old.$PID"
      if ((Test-Path -LiteralPath $old) -and -not (Test-Path -LiteralPath (Join-Path $addons $b))) {
        Rename-Item -LiteralPath $old -NewName $b -ErrorAction SilentlyContinue
      }
    }
  }
  try {
    # The highest version whose two downloads are both there. A version tagged a minute ago may still be uploading
    # (its second zip comes a minute after the first); then the one before it is the newest.
    $newVersion = $null
    foreach ($v in $versions) {
      # 198 is 198-alpha promoted, the same add-on: nothing to install when both are this version
      $n = ($v -split '-')[0]
      if ($oldVersion -and ($oldVersion -split '-')[0] -eq $n -and $testsVersion -and ($testsVersion -split '-')[0] -eq $n -and
          -not $env:ALLSET_FORCE) { $upToDate = $true; $newVersion = $oldVersion; break }
      if (-not (Get-Zip 'AllSet' $v)) { continue }
      if (Get-Zip 'AllSet-Tests' $v) { $newVersion = $v; break }     # not up yet: both or neither
    }
    if (-not $newVersion) {
      if ($oldVersion) { $stays = $true }
      else { Fail "Couldn't find an AllSet download on GitHub. Nothing was changed." }
    }
    if (-not $upToDate -and -not $stays) {
      Write-Host "Downloaded AllSet-$newVersion-forever.zip and AllSet-Tests-$newVersion-forever.zip"
      $new = @{}
      foreach ($z in 'AllSet', 'AllSet-Tests') {
        $out = Expand-Zip $z
        foreach ($a in Get-ZipFolders $z) { if (Test-Path -LiteralPath (Join-Path $out $a)) { $new[$a] = Join-Path $out $a } }
      }
      # Copy each folder next to its old copy first, then swap all. A folder the new version doesn't have goes with the old one.
      foreach ($a in $addonNames) {
        if (-not $new[$a]) { continue }
        try { Copy-Item -LiteralPath $new[$a] -Destination (Join-Path $addons ".$a-new.$PID") -Recurse } catch {
          Fail "Couldn't copy the new version into $addons. $noPermission Nothing was changed."
        }
      }
      foreach ($a in $addonNames) {
        $dest = Join-Path $addons $a
        if (Test-Path -LiteralPath $dest) {
          try { Rename-Item -LiteralPath $dest -NewName ".$a-old.$PID" } catch {
            Undo-Swap
            Fail "Couldn't replace $dest. Close WoW if it is running. $noPermission Nothing was changed."
          }
        }
        if (-not $new[$a]) { continue }
        try { Rename-Item -LiteralPath (Join-Path $addons ".$a-new.$PID") -NewName $a } catch {
          Undo-Swap
          Fail "Couldn't install into $dest. $noPermission The old version was kept."
        }
        $script:swapped += $a
      }
      foreach ($a in $addonNames) {
        $old = Join-Path $addons ".$a-old.$PID"
        if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue }
      }
    }
  } finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
    foreach ($a in $addonNames) {
      $staged = Join-Path $addons ".$a-new.$PID"
      if (Test-Path -LiteralPath $staged) { Remove-Item -LiteralPath $staged -Recurse -Force -ErrorAction SilentlyContinue }
      # Stopped between the renames (window closed, Ctrl+C): put the old version back.
      $old = Join-Path $addons ".$a-old.$PID"
      if (Test-Path -LiteralPath $old) {
        if (Test-Path -LiteralPath (Join-Path $addons $a)) { Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue }
        else { Rename-Item -LiteralPath $old -NewName $a -ErrorAction SilentlyContinue }
      }
    }
  }

  if ($upToDate) { Write-Host "AllSet $newVersion is already installed and up to date." }
  elseif ($stays) { Write-Host "AllSet $oldVersion stays: no newer version has both of its downloads on GitHub yet. Nothing was changed." }
  else {
    if ($oldVersion) { Write-Host "Updated AllSet from $oldVersion to $newVersion in $target" }
    else { Write-Host "Installed AllSet $newVersion in $target" }
    Write-Host "Installed AllSet-Tests $newVersion (the self test, /allset-tests) in $(Join-Path $addons 'AllSet-Tests')"
  }
  Enable-AutoUpdate $wowDir
  exit 0
} catch {
  Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
  if ($script:offline) { exit 3 }   # the watcher tries again
  exit 1
}
