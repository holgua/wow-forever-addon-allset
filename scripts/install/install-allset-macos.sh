#!/bin/bash
# Downloads the newest AllSet version (alphas included) from GitHub Releases
# and installs it into WoW Forever's AddOns folder on macOS, replacing any older copy.
#
# Usage:  bash install-allset-macos.sh
# It looks in /Applications, ~/Applications and on external drives. If WoW is elsewhere, set WOW_DIR:
#   WOW_DIR="/Volumes/Games/World of Warcraft" bash install-allset-macos.sh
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

# Reads the repository's tag list and prints its versions, highest first: 126, 125-beta, 124-alpha, 0.12-alpha, 0.9-alpha
# (one number since 5 Dec 2026, 0.N-alpha before; a single number is newer than every 0.N). One number is one add-on
# (Holger, 7 Dec 2026: a tested alpha is promoted under its number), ordered 198, 198-beta, 198-alpha.
# Tags, not GitHub's release list: the list once left out 0.20-alpha for more than 15 minutes after it was published.
list_versions() {
  grep -Eo '"ref": *"refs/tags/[0-9]+(\.[0-9]+)?(-[0-9A-Za-z]+)?"' \
    | sed 's/.*refs\/tags\/\([^"]*\)"/\1/' \
    | awk '{ split($0, n, /[.-]/); r = ($0 ~ /-alpha$/) ? 0 : ($0 ~ /-/) ? 1 : 2; printf "%d %d %d %s\n", n[1], n[2], r, $0 }' \
    | sort -k1,1nr -k2,2nr -k3,3nr -u | cut -d' ' -f4- || true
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

# This copy's version. Raise it with every change to how the script works: an older copy then replaces itself with
# the newest copy from main and runs that (Holger, 5 Dec 2026: testers shouldn't have to download it again). It does
# so only for a whole copy of this script (first line, its own address, no syntax error) and only once a run; where it
# can't (a folder it may not write to), it stops, changes nothing and says how to download the new one.
SCRIPT_VERSION=4
SCRIPT_URL="https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-macos.sh"
if [ -n "${ALLSET_LATEST_SCRIPT_FILE:-}" ]; then
  latest_script=$(cat "$ALLSET_LATEST_SCRIPT_FILE")   # the tests use a saved copy
else
  latest_script=$(curl -fsSL --proto '=https' --tlsv1.2 --connect-timeout 10 --max-time 20 "$SCRIPT_URL" 2>/dev/null || true)
fi
latest_version=$(printf '%s\n' "$latest_script" | sed -n 's/^SCRIPT_VERSION=\([0-9][0-9]*\)$/\1/p' | head -1 || true)
if [ -n "$latest_version" ] && [ "$latest_version" -gt "$SCRIPT_VERSION" ]; then
  self="${BASH_SOURCE[0]:-}"
  if [ -z "${ALLSET_UPDATED:-}" ] && [ -n "$self" ] && [ -f "$self" ] && [ -w "$self" ] && [ -w "$(dirname "$self")" ] \
     && [ "$(printf '%s\n' "$latest_script" | head -1)" = "#!/bin/bash" ] \
     && printf '%s\n' "$latest_script" | grep -qxF "SCRIPT_URL=\"$SCRIPT_URL\"" \
     && [ "${#latest_script}" -lt 200000 ]; then
    new_copy="$(dirname "$self")/.install-allset-new.$$"
    # Written next to this copy, checked, then moved over it in one step: bash keeps reading the old file it has open.
    if printf '%s\n' "$latest_script" > "$new_copy" && bash -n "$new_copy" 2>/dev/null && mv -f "$new_copy" "$self"; then
      echo "Updated this install script to its newest copy (version $latest_version); running that now."
      ALLSET_UPDATED=1 exec bash "$self" ${1+"$@"}
    fi
    rm -f "$new_copy"
  fi
  echo "Error: This copy of the install script is out of date. Nothing was changed." >&2
  echo "Download the new one and run that instead: $SCRIPT_URL" >&2
  echo "In the browser, right-click that link and choose Save Link As (or open it and press Ctrl+S), save it to Downloads in place of this copy, then run it as before: bash ~/Downloads/install-allset-macos.sh" >&2
  exit 1
fi

REPO="holgua/wow-forever-addon-allset"
GAME_PROCESS="^World of Warcraft"
NO_PERMISSION_HINT="Check the folder's permissions in Finder (Get Info), or ask the folder's owner to run the script."

if [ -z "${WOW_DIR:-}" ]; then
  found=()
  for candidate in \
    "/Applications/World of Warcraft" \
    "$HOME/Applications/World of Warcraft" \
    /Volumes/*/"World of Warcraft" \
    /Volumes/*/Applications/"World of Warcraft" \
    /Volumes/*/Games/"World of Warcraft"; do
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
  echo "  WOW_DIR=\"/Volumes/Games/World of Warcraft\" bash $0" >&2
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
  # 198-beta and 198 are 198-alpha promoted, the same add-on: nothing to install
  if [ -n "$old_version" ] && [ "${old_version%%-*}" = "${v%%-*}" ] && [ -z "${ALLSET_FORCE:-}" ]; then
    echo "AllSet $old_version is already installed and up to date."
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
