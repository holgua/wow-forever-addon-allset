#!/bin/bash
# Downloads the newest AllSet version (alphas included) from GitHub Releases
# and installs it into WoW Forever's AddOns folder on macOS.
#
# Usage:  bash install-allset-macos.sh
# If WoW isn't in /Applications/World of Warcraft, set WOW_DIR:
#   WOW_DIR="/Volumes/Games/World of Warcraft" bash install-allset-macos.sh
set -euo pipefail

REPO="holgua/wow-forever-addon-allset"
WOW_DIR="${WOW_DIR:-/Applications/World of Warcraft}"
GAME_DIR="$WOW_DIR/_forever_"
ADDONS="$GAME_DIR/Interface/AddOns"

if [ ! -d "$GAME_DIR" ]; then
  echo "WoW Forever not found at: $GAME_DIR" >&2
  echo "Set WOW_DIR to your World of Warcraft folder, for example:" >&2
  echo "  WOW_DIR=\"/Volumes/Games/World of Warcraft\" $0" >&2
  exit 1
fi

if pgrep -x "World of Warcraft" >/dev/null 2>&1; then
  echo "Note: WoW is running. After installing, type /reload in game (or log out and back in)."
fi

# Newest release first (the API lists them newest first, pre-releases included).
auth=()   # GITHUB_TOKEN is optional; the script checks use it to avoid GitHub's rate limit
if [ -n "${GITHUB_TOKEN:-}" ]; then auth=(-H "Authorization: Bearer $GITHUB_TOKEN"); fi
url=$(curl -fsSL ${auth[@]+"${auth[@]}"} "https://api.github.com/repos/$REPO/releases?per_page=10" \
  | grep -o '"browser_download_url": *"[^"]*-forever\.zip"' \
  | head -1 | sed 's/.*"\(https[^"]*\)"/\1/')

if [ -z "$url" ]; then
  echo "Couldn't find an AllSet download on GitHub." >&2
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

echo "Downloading $(basename "$url")"
curl -fsSL "$url" -o "$tmp/AllSet.zip"
unzip -q "$tmp/AllSet.zip" -d "$tmp/unzipped"

if [ ! -f "$tmp/unzipped/AllSet/AllSet.toc" ]; then
  echo "The download doesn't contain AllSet/AllSet.toc; nothing was changed." >&2
  exit 1
fi

mkdir -p "$ADDONS"
rm -rf "$ADDONS/AllSet"
mv "$tmp/unzipped/AllSet" "$ADDONS/AllSet"

version=$(sed -n 's/^## Version: *//p' "$ADDONS/AllSet/AllSet.toc" | tr -d '\r')
echo "Installed AllSet $version in $ADDONS/AllSet"
