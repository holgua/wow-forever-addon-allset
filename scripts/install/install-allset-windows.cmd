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
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$repo = 'holgua/wow-forever-addon-allset'
$noPermission = 'Right-click the script and choose "Run as administrator", or check the folder''s permissions.'

function Fail($message) { throw $message }

# The only place a download may come from: this repository's GitHub Releases.
$downloadUrlPattern = '^https://github\.com/holgua/wow-forever-addon-allset/releases/download/[0-9A-Za-z._-]+/AllSet-[0-9A-Za-z._-]+-forever\.zip$'
$allowedFile = '^(.+\.(lua|toc|xml|tga|blp|ttf|ogg|mp3|txt|md)|LICENSE)$'

# What an unpacked AllSet download may contain: one AllSet folder with plain add-on files.
# No links, no hidden files, nothing a computer would run outside the game.
function Test-Package($dir) {
  if (-not (Test-Path -LiteralPath (Join-Path $dir 'AllSet\AllSet.toc'))) { Fail "The download doesn't contain AllSet\AllSet.toc. Nothing was changed." }
  foreach ($e in Get-ChildItem -LiteralPath $dir -Force) {
    if ($e.Name -ne 'AllSet') { Fail "The download contains something besides the AllSet folder ($($e.Name)). Nothing was changed." }
  }
  foreach ($e in Get-ChildItem -LiteralPath (Join-Path $dir 'AllSet') -Recurse -Force) {
    $rel = $e.FullName.Substring($dir.Length).TrimStart('\')
    if ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) { Fail "The download contains a link ($rel). Nothing was changed." }
    if ($e.Name.StartsWith('.')) { Fail "The download contains a hidden file ($rel). Nothing was changed." }
    if (-not $e.PSIsContainer -and $e.Name -notmatch $allowedFile) { Fail "The download contains a file AllSet never ships ($rel). Nothing was changed." }
  }
}

# The asset of the highest version, such as 0.12-alpha, 1.0-beta or 1.3. Not the first in the list:
# GitHub lists 0.9 before 0.10 and 0.12.
$versionedZip = '^AllSet-(\d+)\.(\d+)(-[0-9A-Za-z]+)?-forever\.zip$'
function Select-Newest($releases) {
  @($releases | ForEach-Object { $_.assets } | Where-Object { $_.name -cmatch $versionedZip } |
    Sort-Object -Descending -Property @{ Expression = { [int]($_.name -creplace $versionedZip, '$1') } },
                                      @{ Expression = { [int]($_.name -creplace $versionedZip, '$2') } }) | Select-Object -First 1
}

function Read-TocVersion($toc) {
  $m = Select-String -LiteralPath $toc -Pattern '^## Version:\s*(.+)$' | Select-Object -First 1
  if ($m) { return $m.Matches[0].Groups[1].Value.Trim() } else { return 'unknown version' }
}

try {
  # Used by the tests in tests\: check an unpacked folder, or pick from a saved release list, and stop.
  if ($env:ALLSET_CHECK_ONLY) { Test-Package $env:ALLSET_CHECK_ONLY; Write-Host 'Package OK'; exit 0 }
  if ($env:ALLSET_PICK_ONLY) {
    $saved = Get-Content -LiteralPath $env:ALLSET_PICK_ONLY -Raw | ConvertFrom-Json
    Write-Host (Select-Newest $saved).browser_download_url; exit 0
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

  if (Get-Process -Name 'Wow*' -ErrorAction SilentlyContinue) {
    Write-Host 'Note: WoW is running. After installing, type /reload in game (or log out and back in).'
  }

  # All recent releases, pre-releases included.
  $officialApi = "https://api.github.com/repos/$repo/releases?per_page=100"
  $releasesUrl = if ($env:ALLSET_RELEASES_URL) { $env:ALLSET_RELEASES_URL } else { $officialApi }   # the tests point this at a dead address
  $headers = @{ 'User-Agent' = 'AllSet-installer' }
  # Only GitHub's own test machines send a token, and only to GitHub; a token in a tester's environment is never used.
  if ($env:GITHUB_ACTIONS -eq 'true' -and $env:GITHUB_TOKEN -and $releasesUrl -eq $officialApi) { $headers['Authorization'] = "Bearer $env:GITHUB_TOKEN" }
  # GitHub doesn't list releases newest first, so read every page (100 releases each, up to 1,000).
  $releases = @()
  for ($page = 1; $page -le 10; $page++) {
    try {
      if ($releasesUrl -notmatch '^https://') { throw 'not https' }
      $answer = Invoke-RestMethod -Uri "$releasesUrl&page=$page" -Headers $headers -TimeoutSec 30
    } catch {
      $status = 0
      if ($_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
      if ($status -eq 403 -or $status -eq 429) { Fail "GitHub is refusing to answer for now: too many requests from your network in the last hour. Try again later." }
      if ($status) { Fail "GitHub answered with an error (HTTP $status) when asked for the newest version. Try again later." }
      Fail "Couldn't reach GitHub to look for the newest version. Check your internet connection and try again."
    }
    $batch = @($answer | ForEach-Object { $_ })
    $releases += $batch
    if ($batch.Count -lt 100) { break }
  }
  $asset = Select-Newest $releases
  if (-not $asset) { Fail "Couldn't find an AllSet download on GitHub." }
  if ($asset.browser_download_url -cnotmatch $downloadUrlPattern) { Fail "Refusing to download from an unexpected address: $($asset.browser_download_url)" }
  if ($asset.size -gt 20000000) { Fail "The download is unexpectedly large. Nothing was changed." }
  $newVersion = $asset.name -replace '^AllSet-', '' -replace '-forever\.zip$', ''

  if ($oldVersion -eq $newVersion -and -not $env:ALLSET_FORCE) {
    Write-Host "AllSet $newVersion is already installed and up to date."
    exit 0
  }

  $tmp = Join-Path ([IO.Path]::GetTempPath()) ("allset-" + [Guid]::NewGuid())
  $staged = Join-Path $addons ".AllSet-new.$PID"
  $backup = Join-Path $addons ".AllSet-old.$PID"
  New-Item -ItemType Directory -Path $tmp | Out-Null
  try {
    Write-Host "Downloading $($asset.name)"
    $zip = Join-Path $tmp 'AllSet.zip'
    try {
      Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -UseBasicParsing -Headers @{ 'User-Agent' = 'AllSet-installer' } -TimeoutSec 120
    } catch {
      Fail "The download failed. Check your internet connection and try again. Nothing was changed."
    }
    if ((Get-Item -LiteralPath $zip).Length -gt 20000000) { Fail "The download is unexpectedly large. Nothing was changed." }
    # .NET directly rather than Expand-Archive, which breaks when started from PowerShell 7
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    # Look inside before unpacking: only paths under AllSet/, no "..".
    try { $archive = [IO.Compression.ZipFile]::OpenRead($zip) } catch { Fail "The download is damaged. Try again. Nothing was changed." }
    try {
      foreach ($entry in $archive.Entries) {
        $name = $entry.FullName
        if (-not $name.StartsWith('AllSet/')) { Fail "The download contains something outside the AllSet folder ($name). Nothing was changed." }
        if ($name.Contains('..') -or $name.Contains('\') -or $name.Contains(':')) { Fail "The download contains an unsafe path ($name). Nothing was changed." }
      }
    } finally { $archive.Dispose() }
    try {
      [IO.Compression.ZipFile]::ExtractToDirectory($zip, (Join-Path $tmp 'unzipped'))
    } catch {
      Fail "The download is damaged. Try again. Nothing was changed."
    }
    Test-Package (Join-Path $tmp 'unzipped')
    $new = Join-Path $tmp 'unzipped\AllSet'

    # Copy next to the old copy first, then swap, so a failure never leaves AllSet half installed.
    try { Copy-Item -LiteralPath $new -Destination $staged -Recurse } catch {
      Fail "Couldn't copy the new version into $addons. $noPermission Nothing was changed."
    }
    if (Test-Path -LiteralPath $target) {
      try { Rename-Item -LiteralPath $target -NewName (Split-Path -Leaf $backup) } catch {
        Fail "Couldn't replace $target. Close WoW if it is running. $noPermission Nothing was changed."
      }
    }
    try { Rename-Item -LiteralPath $staged -NewName 'AllSet' } catch {
      if (Test-Path -LiteralPath $backup) { Rename-Item -LiteralPath $backup -NewName 'AllSet' }
      Fail "Couldn't install into $target. $noPermission The old version was kept."
    }
  } finally {
    foreach ($d in $tmp, $staged) {
      if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue }
    }
    # Stopped between the two renames (window closed, Ctrl+C): put the old version back.
    if (Test-Path -LiteralPath $backup) {
      if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $backup -Recurse -Force -ErrorAction SilentlyContinue }
      else { Rename-Item -LiteralPath $backup -NewName 'AllSet' -ErrorAction SilentlyContinue }
    }
  }

  if ($oldVersion) { Write-Host "Updated AllSet from $oldVersion to $newVersion in $target" }
  else { Write-Host "Installed AllSet $newVersion in $target" }
  exit 0
} catch {
  Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
  exit 1
}
