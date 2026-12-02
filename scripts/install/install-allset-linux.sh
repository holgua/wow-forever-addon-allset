#!/bin/bash
# Downloads the newest AllSet version (alphas included) from GitHub Releases
# and installs it into WoW Forever's AddOns folder on Linux (Wine, Lutris, Steam/Proton).
#
# Usage:  bash install-allset-linux.sh
# It looks for WoW in the usual Wine prefixes. If yours is elsewhere, set WOW_DIR to the
# "World of Warcraft" folder:
#   WOW_DIR="$HOME/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft" bash install-allset-linux.sh
set -euo pipefail
shopt -s nullglob

REPO="holgua/wow-forever-addon-allset"
WOW_SUBDIR="drive_c/Program Files (x86)/World of Warcraft"

if [ -z "${WOW_DIR:-}" ]; then
  for candidate in \
    "$HOME/Games/battlenet/$WOW_SUBDIR" \
    "$HOME/Games/battle-net/$WOW_SUBDIR" \
    "$HOME/Games/world-of-warcraft/$WOW_SUBDIR" \
    "$HOME/.wine/$WOW_SUBDIR" \
    "$HOME"/Games/*/"$WOW_SUBDIR" \
    "$HOME"/.local/share/Steam/steamapps/compatdata/*/pfx/"$WOW_SUBDIR" \
    "$HOME"/.steam/steam/steamapps/compatdata/*/pfx/"$WOW_SUBDIR" \
    "$HOME"/.var/app/com.usebottles.bottles/data/bottles/bottles/*/"$WOW_SUBDIR"; do
    if [ -d "$candidate/_forever_" ]; then WOW_DIR="$candidate"; break; fi
  done
fi

if [ -z "${WOW_DIR:-}" ] || [ ! -d "$WOW_DIR/_forever_" ]; then
  echo "WoW Forever not found${WOW_DIR:+ at: $WOW_DIR/_forever_}." >&2
  echo "Set WOW_DIR to your World of Warcraft folder, for example:" >&2
  echo "  WOW_DIR=\"\$HOME/Games/battlenet/$WOW_SUBDIR\" bash $0" >&2
  exit 1
fi
ADDONS="$WOW_DIR/_forever_/Interface/AddOns"

if pgrep -if "wow.*\.exe" >/dev/null 2>&1; then
  echo "Note: WoW seems to be running. After installing, type /reload in game (or log out and back in)."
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
if command -v unzip >/dev/null 2>&1; then
  unzip -q "$tmp/AllSet.zip" -d "$tmp/unzipped"
elif command -v python3 >/dev/null 2>&1; then
  python3 -m zipfile -e "$tmp/AllSet.zip" "$tmp/unzipped"
else
  echo "Needs unzip or python3 to unpack the download. Install unzip and run again." >&2
  exit 1
fi

if [ ! -f "$tmp/unzipped/AllSet/AllSet.toc" ]; then
  echo "The download doesn't contain AllSet/AllSet.toc; nothing was changed." >&2
  exit 1
fi

mkdir -p "$ADDONS"
rm -rf "$ADDONS/AllSet"
mv "$tmp/unzipped/AllSet" "$ADDONS/AllSet"

version=$(sed -n 's/^## Version: *//p' "$ADDONS/AllSet/AllSet.toc" | tr -d '\r')
echo "Installed AllSet $version in $ADDONS/AllSet"
