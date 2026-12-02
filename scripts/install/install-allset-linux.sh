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

fail() { echo "Error: $*" >&2; exit 1; }

# The only place a download may come from: this repository's GitHub Releases.
DOWNLOAD_URL_PATTERN='^https://github\.com/holgua/wow-forever-addon-allset/releases/download/[0-9A-Za-z._-]+/AllSet-[0-9A-Za-z._-]+-forever\.zip$'

# What an unpacked AllSet download may contain: one AllSet folder with plain add-on files.
# No links, no hidden files, nothing a computer would run outside the game.
check_package() {
  local dir="$1" entry rel
  [ -f "$dir/AllSet/AllSet.toc" ] || fail "The download doesn't contain AllSet/AllSet.toc. Nothing was changed."
  for entry in "$dir"/* "$dir"/.[!.]* "$dir"/..?*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    [ "$entry" = "$dir/AllSet" ] || fail "The download contains something besides the AllSet folder ($(basename "$entry")). Nothing was changed."
  done
  while IFS= read -r -d '' entry; do
    rel=${entry#"$dir"/}
    if [ -L "$entry" ]; then fail "The download contains a link ($rel). Nothing was changed."; fi
    if [ -d "$entry" ]; then
      case "$(basename "$entry")" in .*) fail "The download contains a hidden folder ($rel). Nothing was changed.";; esac
      continue
    fi
    [ -f "$entry" ] || fail "The download contains an unexpected item ($rel). Nothing was changed."
    case "$(basename "$entry")" in
      .*) fail "The download contains a hidden file ($rel). Nothing was changed." ;;
      *.lua|*.toc|*.xml|*.tga|*.blp|*.ttf|*.ogg|*.mp3|*.txt|*.md|LICENSE) ;;
      *) fail "The download contains a file AllSet never ships ($rel). Nothing was changed." ;;
    esac
  done < <(find "$dir/AllSet" -mindepth 1 -print0)
}

# Reads the repository's tag list and prints its versions, highest first: 1.10, 1.9, 1.0-beta, 0.12-alpha, 0.9-alpha.
# Tags, not GitHub's release list: the list once left out 0.20-alpha for more than 15 minutes after it was published.
list_versions() {
  grep -Eo '"ref": *"refs/tags/[0-9]+\.[0-9]+(-[0-9A-Za-z]+)?"' \
    | sed 's/.*refs\/tags\/\([^"]*\)"/\1/' \
    | awk '{ split($0, n, /[.-]/); printf "%d %d %s\n", n[1], n[2], $0 }' \
    | sort -k1,1nr -k2,2nr -u | cut -d' ' -f3- || true
}

# Used by the tests in tests/: check an unpacked folder, or sort a saved tag list, and stop.
if [ -n "${ALLSET_CHECK_ONLY:-}" ]; then
  check_package "$ALLSET_CHECK_ONLY"
  echo "Package OK"
  exit 0
fi
if [ -n "${ALLSET_PICK_ONLY:-}" ]; then
  list_versions < "$ALLSET_PICK_ONLY"
  exit 0
fi

# This copy's version. Raise it with every change to how the script works: an older copy then stops and
# says to download the new one, instead of quietly doing what the old one did. The script never runs the new copy itself.
SCRIPT_VERSION=2
SCRIPT_URL="https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-linux.sh"
if [ -n "${ALLSET_LATEST_SCRIPT_FILE:-}" ]; then
  latest_script=$(cat "$ALLSET_LATEST_SCRIPT_FILE")   # the tests use a saved copy
else
  latest_script=$(curl -fsSL --proto '=https' --tlsv1.2 --connect-timeout 10 --max-time 20 "$SCRIPT_URL" 2>/dev/null || true)
fi
latest_version=$(printf '%s\n' "$latest_script" | sed -n 's/^SCRIPT_VERSION=\([0-9][0-9]*\)$/\1/p' | head -1 || true)
if [ -n "$latest_version" ] && [ "$latest_version" -gt "$SCRIPT_VERSION" ]; then
  echo "Error: This copy of the install script is out of date. Nothing was changed." >&2
  echo "Download the new one and run that instead: $SCRIPT_URL" >&2
  exit 1
fi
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

# Every version tag of this repository: one request, test versions included.
official_api="https://api.github.com/repos/$REPO/git/matching-refs/tags"
tags_url="${ALLSET_RELEASES_URL:-$official_api}"   # the tests point this at a dead address
auth=()
# Only GitHub's own test machines send a token, and only to GitHub; a token in a tester's environment is never used.
if [ "${GITHUB_ACTIONS:-}" = "true" ] && [ -n "${GITHUB_TOKEN:-}" ] && [ "$tags_url" = "$official_api" ]; then
  auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi
if [ -n "${ALLSET_TAGS_FILE:-}" ]; then
  # The tests read a saved tag list instead; downloads still come only from this repository.
  response="$(cat "$ALLSET_TAGS_FILE")"$'\n200'
else
  response=$(curl -sSL --proto '=https' --tlsv1.2 --connect-timeout 15 --max-time 60 ${auth[@]+"${auth[@]}"} \
    -w '\n%{http_code}' "$tags_url" 2>/dev/null) \
    || fail "Couldn't reach GitHub to look for the newest version. Check your internet connection and try again."
fi
status=${response##*$'\n'}
case "$status" in
  200) ;;
  403|429) fail "GitHub is refusing to answer for now: too many requests from your network in the last hour. Try again later." ;;
  *) fail "GitHub answered with an error (HTTP $status) when asked for the newest version. Try again later." ;;
esac
versions=$(printf '%s' "${response%$'\n'*}" | list_versions | head -5 || true)
[ -n "$versions" ] || fail "Couldn't find an AllSet version on GitHub."

tmp=$(mktemp -d)
staged="$ADDONS/.AllSet-new.$$"
backup="$ADDONS/.AllSet-old.$$"
# Stopped between the two moves below (Ctrl-C, a closed window): put the old version back.
cleanup() {
  rm -rf "$tmp" "$staged"
  if [ -e "$backup" ]; then
    if [ -e "$TARGET" ]; then rm -rf "$backup"; else mv "$backup" "$TARGET" 2>/dev/null || true; fi
  fi
}
trap cleanup EXIT

# The highest version whose download is there. A version tagged a minute ago may still be uploading;
# then the one before it is the newest.
new_version=""
for v in $versions; do
  if [ "$old_version" = "$v" ] && [ -z "${ALLSET_FORCE:-}" ]; then
    echo "AllSet $v is already installed and up to date."
    exit 0
  fi
  url="https://github.com/$REPO/releases/download/$v/AllSet-$v-forever.zip"
  printf '%s' "$url" | grep -Eq "$DOWNLOAD_URL_PATTERN" \
    || fail "Refusing to download from an unexpected address: $url"
  status=$(curl -sSL --proto '=https' --proto-redir '=https' --tlsv1.2 --connect-timeout 15 --max-time 300 --max-filesize 20000000 \
    -w '%{http_code}' "$url" -o "$tmp/AllSet.zip" 2>/dev/null) \
    || fail "The download failed. Check your internet connection and try again. Nothing was changed."
  case "$status" in
    200) new_version=$v; break ;;
    404) rm -f "$tmp/AllSet.zip" ;;
    *) fail "The download failed (HTTP $status). Try again later. Nothing was changed." ;;
  esac
done
[ -n "$new_version" ] || fail "Couldn't find an AllSet download on GitHub. Nothing was changed."
echo "Downloaded AllSet-$new_version-forever.zip"
if command -v unzip >/dev/null 2>&1; then
  # Look inside before unpacking: only paths under AllSet/, no "..", no links.
  names=$(unzip -Z1 "$tmp/AllSet.zip" 2>/dev/null) || fail "The download is damaged. Try again. Nothing was changed."
  while IFS= read -r name; do
    case "$name" in AllSet/*) ;; *) fail "The download contains something outside the AllSet folder ($name). Nothing was changed." ;; esac
    case "$name" in *..*|*\\*) fail "The download contains an unsafe path ($name). Nothing was changed." ;; esac
  done <<< "$names"
  if unzip -Z "$tmp/AllSet.zip" 2>/dev/null | grep -q '^l'; then
    fail "The download contains a link. Nothing was changed."
  fi
  unzip -q "$tmp/AllSet.zip" -d "$tmp/unzipped" 2>/dev/null || fail "The download is damaged. Try again. Nothing was changed."
elif command -v python3 >/dev/null 2>&1; then
  python3 -m zipfile -e "$tmp/AllSet.zip" "$tmp/unzipped" 2>/dev/null || fail "The download is damaged. Try again. Nothing was changed."
else
  fail "Needs unzip or python3 to unpack the download. Install unzip and run again. Nothing was changed."
fi
check_package "$tmp/unzipped"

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
