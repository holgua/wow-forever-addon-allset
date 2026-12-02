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
# If WoW is installed somewhere unusual, set WOW_DIR to the "World of Warcraft" folder first:
#   set WOW_DIR=D:\Games\World of Warcraft
# ALLSET_FORCE=1 reinstalls even when the newest version is already installed.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$repo = 'holgua/wow-forever-addon-allset'
$noPermission = 'Right-click the script and choose "Run as administrator", or check the folder''s permissions.'

function Fail($message) { throw $message }

function Read-TocVersion($toc) {
  $m = Select-String -LiteralPath $toc -Pattern '^## Version:\s*(.+)$' | Select-Object -First 1
  if ($m) { return $m.Matches[0].Groups[1].Value.Trim() } else { return 'unknown version' }
}

try {
  $wowDir = $env:WOW_DIR
  if (-not $wowDir) {
    # Battle.net records the install folder, for example C:\Program Files (x86)\World of Warcraft\_retail_\
    foreach ($key in 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft',
                     'HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft') {
      $p = (Get-ItemProperty -Path $key -ErrorAction SilentlyContinue).InstallPath
      if ($p) {
        $parent = Split-Path -Parent ($p.TrimEnd('\'))
        if (Test-Path -LiteralPath (Join-Path $parent '_forever_')) { $wowDir = $parent; break }
      }
    }
  }
  if (-not $wowDir) {
    foreach ($c in "${env:ProgramFiles(x86)}\World of Warcraft", "$env:ProgramFiles\World of Warcraft") {
      if ($c -and (Test-Path -LiteralPath (Join-Path $c '_forever_'))) { $wowDir = $c; break }
    }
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

  # Newest release first (the API lists them newest first, pre-releases included).
  $headers = @{ 'User-Agent' = 'AllSet-installer' }
  if ($env:GITHUB_TOKEN) { $headers['Authorization'] = "Bearer $env:GITHUB_TOKEN" }   # optional; the script checks use it
  $releasesUrl = if ($env:ALLSET_RELEASES_URL) { $env:ALLSET_RELEASES_URL } else { "https://api.github.com/repos/$repo/releases?per_page=10" }
  try {
    $releases = Invoke-RestMethod -Uri $releasesUrl -Headers $headers -TimeoutSec 30
  } catch {
    Fail "Couldn't reach GitHub to look for the newest version. Check your internet connection and try again."
  }
  $asset = $null
  foreach ($r in $releases) {
    $asset = $r.assets | Where-Object { $_.name -like '*-forever.zip' } | Select-Object -First 1
    if ($asset) { break }
  }
  if (-not $asset) { Fail "Couldn't find an AllSet download on GitHub." }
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
    try {
      # .NET directly rather than Expand-Archive, which breaks when started from PowerShell 7
      Add-Type -AssemblyName System.IO.Compression.FileSystem
      [IO.Compression.ZipFile]::ExtractToDirectory($zip, (Join-Path $tmp 'unzipped'))
    } catch {
      Fail "The download is damaged. Try again. Nothing was changed."
    }
    $new = Join-Path $tmp 'unzipped\AllSet'
    if (-not (Test-Path -LiteralPath (Join-Path $new 'AllSet.toc'))) {
      Fail "The download doesn't contain AllSet\AllSet.toc. Nothing was changed."
    }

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
    foreach ($d in $tmp, $staged, $backup) {
      if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue }
    }
  }

  if ($oldVersion) { Write-Host "Updated AllSet from $oldVersion to $newVersion in $target" }
  else { Write-Host "Installed AllSet $newVersion in $target" }
  exit 0
} catch {
  Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
  exit 1
}
