<# : Windows batch part: runs the PowerShell part below. Double-click this file to run it.
@echo off
powershell -NoProfile -ExecutionPolicy Bypass -Command "$f='%~f0'; iex ((Get-Content -LiteralPath $f) -join [Environment]::NewLine)"
set code=%errorlevel%
if not defined ALLSET_NO_PAUSE pause
exit /b %code%
#>
# Downloads the newest AllSet version (alphas included) from GitHub Releases
# and installs it into WoW Forever's AddOns folder on Windows.
# If WoW is installed somewhere unusual, set WOW_DIR to the "World of Warcraft" folder first:
#   set WOW_DIR=D:\Games\World of Warcraft
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$repo = 'holgua/wow-forever-addon-allset'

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
    throw "WoW Forever not found. Set WOW_DIR to your World of Warcraft folder, for example: set WOW_DIR=D:\Games\World of Warcraft"
  }
  $addons = Join-Path $wowDir '_forever_\Interface\AddOns'

  if (Get-Process -Name 'Wow*' -ErrorAction SilentlyContinue) {
    Write-Host 'Note: WoW is running. After installing, type /reload in game (or log out and back in).'
  }

  # Newest release first (the API lists them newest first, pre-releases included).
  $headers = @{ 'User-Agent' = 'AllSet-installer' }
  if ($env:GITHUB_TOKEN) { $headers['Authorization'] = "Bearer $env:GITHUB_TOKEN" }   # optional; the script checks use it
  $releases = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases?per_page=10" -Headers $headers
  $asset = $null
  foreach ($r in $releases) {
    $asset = $r.assets | Where-Object { $_.name -like '*-forever.zip' } | Select-Object -First 1
    if ($asset) { break }
  }
  if (-not $asset) { throw "Couldn't find an AllSet download on GitHub." }

  $tmp = Join-Path ([IO.Path]::GetTempPath()) ("allset-" + [Guid]::NewGuid())
  New-Item -ItemType Directory -Path $tmp | Out-Null
  try {
    Write-Host "Downloading $($asset.name)"
    $zip = Join-Path $tmp 'AllSet.zip'
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -UseBasicParsing -Headers @{ 'User-Agent' = 'AllSet-installer' }
    # .NET directly rather than Expand-Archive, which breaks when started from PowerShell 7
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, (Join-Path $tmp 'unzipped'))
    $new = Join-Path $tmp 'unzipped\AllSet'
    if (-not (Test-Path -LiteralPath (Join-Path $new 'AllSet.toc'))) {
      throw "The download doesn't contain AllSet\AllSet.toc; nothing was changed."
    }
    New-Item -ItemType Directory -Path $addons -Force | Out-Null
    $target = Join-Path $addons 'AllSet'
    if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
    Move-Item -LiteralPath $new -Destination $target
  } finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
  }

  $version = (Select-String -LiteralPath (Join-Path $target 'AllSet.toc') -Pattern '^## Version:\s*(.+)$').Matches[0].Groups[1].Value.Trim()
  Write-Host "Installed AllSet $version in $target"
  exit 0
} catch {
  Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
  exit 1
}
