#!/bin/bash
# Downloads the newest AllSet version (alphas included) from GitHub Releases and installs it into
# WoW Forever's AddOns folder on Linux (Wine, Lutris, Steam/Proton, Bottles), replacing any older copy.
#
# Usage:  bash install-allset-linux.sh
# It looks for WoW in the usual Wine prefixes. If yours is elsewhere, set WOW_DIR to the
# "World of Warcraft" folder:
#   WOW_DIR="$HOME/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft" bash install-allset-linux.sh
# ALLSET_FORCE=1 reinstalls even when the newest version is already installed.
set -euo pipefail
shopt -s nullglob

REPO="holgua/wow-forever-addon-allset"
GAME_PROCESS="wow.*\.exe"
NO_PERMISSION_HINT="Check the folder's owner and permissions (ls -ld), or run the script as the user who owns the Wine prefix."
WOW_SUBDIR="drive_c/Program Files (x86)/World of Warcraft"

if [ -z "${WOW_DIR:-}" ]; then
  found=()
  for candidate in \
    "$HOME/Games/battlenet/$WOW_SUBDIR" \
    "$HOME/Games/battle-net/$WOW_SUBDIR" \
    "$HOME/Games/world-of-warcraft/$WOW_SUBDIR" \
    "$HOME/.wine/$WOW_SUBDIR" \
    "$HOME"/Games/*/"$WOW_SUBDIR" \
    "$HOME"/.local/share/Steam/steamapps/compatdata/*/pfx/"$WOW_SUBDIR" \
    "$HOME"/.steam/steam/steamapps/compatdata/*/pfx/"$WOW_SUBDIR" \
    "$HOME"/.var/app/com.usebottles.bottles/data/bottles/bottles/*/"$WOW_SUBDIR"; do
    if [ -d "$candidate/_forever_" ]; then
      dup=""
      for f in ${found[@]+"${found[@]}"}; do [ "$f" -ef "$candidate" ] && dup=1; done
      [ -n "$dup" ] || found+=("$candidate")
    fi
  done
  if [ ${#found[@]} -gt 1 ]; then
    echo "Error: Found WoW Forever in more than one place:" >&2
    printf '  %s\n' "${found[@]}" >&2
    echo "Pick one with WOW_DIR, for example:" >&2
    echo "  WOW_DIR=\"${found[0]}\" bash $0" >&2
    exit 1
  fi
  WOW_DIR="${found[0]:-}"
fi

if [ -z "${WOW_DIR:-}" ] || [ ! -d "$WOW_DIR/_forever_" ]; then
  echo "Error: WoW Forever not found${WOW_DIR:+ at: $WOW_DIR/_forever_}." >&2
  echo "Set WOW_DIR to your World of Warcraft folder, for example:" >&2
  echo "  WOW_DIR=\"\$HOME/Games/battlenet/$WOW_SUBDIR\" bash $0" >&2
  exit 1
fi

fail() { echo "Error: $*" >&2; exit 1; }

ADDONS="$WOW_DIR/_forever_/Interface/AddOns"
TARGET="$ADDONS/AllSet"
echo "WoW Forever: $WOW_DIR/_forever_"

# Can we write there? Check before downloading anything.
mkdir -p "$ADDONS" 2>/dev/null || fail "Can't create $ADDONS. $NO_PERMISSION_HINT"
probe="$ADDONS/.allset-write-test.$$"
( : > "$probe" ) 2>/dev/null || fail "No permission to write to $ADDONS. $NO_PERMISSION_HINT"
rm -f "$probe"

old_version=""
if [ -f "$TARGET/AllSet.toc" ]; then
  old_version=$(sed -n 's/^## Version: *//p' "$TARGET/AllSet.toc" | tr -d '\r')
  [ -n "$old_version" ] || old_version="unknown version"
elif [ -e "$TARGET" ]; then
  old_version="damaged copy"
fi

if pgrep -if "$GAME_PROCESS" >/dev/null 2>&1; then
  echo "Note: WoW seems to be running. After installing, type /reload in game (or log out and back in)."
fi

# Newest release first (the API lists them newest first, pre-releases included).
auth=()   # GITHUB_TOKEN is optional; the script checks use it to avoid GitHub's rate limit
if [ -n "${GITHUB_TOKEN:-}" ]; then auth=(-H "Authorization: Bearer $GITHUB_TOKEN"); fi
releases_url="${ALLSET_RELEASES_URL:-https://api.github.com/repos/$REPO/releases?per_page=10}"
releases=$(curl -fsSL --connect-timeout 15 ${auth[@]+"${auth[@]}"} "$releases_url" 2>/dev/null) \
  || fail "Couldn't reach GitHub to look for the newest version. Check your internet connection and try again."
url=$(printf '%s' "$releases" | grep -o '"browser_download_url": *"[^"]*-forever\.zip"' \
  | head -1 | sed 's/.*"\(https[^"]*\)"/\1/' || true)
[ -n "$url" ] || fail "Couldn't find an AllSet download on GitHub."

zip_name=$(basename "$url")
new_version=${zip_name#AllSet-}
new_version=${new_version%-forever.zip}

if [ "$old_version" = "$new_version" ] && [ -z "${ALLSET_FORCE:-}" ]; then
  echo "AllSet $new_version is already installed and up to date."
  exit 0
fi

tmp=$(mktemp -d)
staged="$ADDONS/.AllSet-new.$$"
backup="$ADDONS/.AllSet-old.$$"
cleanup() { rm -rf "$tmp" "$staged" "$backup"; }
trap cleanup EXIT

echo "Downloading $zip_name"
curl -fsSL --connect-timeout 15 "$url" -o "$tmp/AllSet.zip" 2>/dev/null \
  || fail "The download failed. Check your internet connection and try again. Nothing was changed."
if command -v unzip >/dev/null 2>&1; then
  unzip -q "$tmp/AllSet.zip" -d "$tmp/unzipped" 2>/dev/null || fail "The download is damaged. Try again. Nothing was changed."
elif command -v python3 >/dev/null 2>&1; then
  python3 -m zipfile -e "$tmp/AllSet.zip" "$tmp/unzipped" 2>/dev/null || fail "The download is damaged. Try again. Nothing was changed."
else
  fail "Needs unzip or python3 to unpack the download. Install unzip and run again. Nothing was changed."
fi
[ -f "$tmp/unzipped/AllSet/AllSet.toc" ] || fail "The download doesn't contain AllSet/AllSet.toc. Nothing was changed."

# Copy next to the old copy first, then swap, so a failure never leaves AllSet half installed.
cp -R "$tmp/unzipped/AllSet" "$staged" 2>/dev/null || fail "Couldn't copy the new version into $ADDONS. $NO_PERMISSION_HINT Nothing was changed."
if [ -e "$TARGET" ]; then
  mv "$TARGET" "$backup" 2>/dev/null || fail "Couldn't replace $TARGET. $NO_PERMISSION_HINT Nothing was changed."
fi
if ! mv "$staged" "$TARGET" 2>/dev/null; then
  [ -e "$backup" ] && mv "$backup" "$TARGET"
  fail "Couldn't install into $TARGET. $NO_PERMISSION_HINT The old version was kept."
fi

if [ -n "$old_version" ]; then
  echo "Updated AllSet from $old_version to $new_version in $TARGET"
else
  echo "Installed AllSet $new_version in $TARGET"
fi
