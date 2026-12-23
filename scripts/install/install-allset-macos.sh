#!/bin/bash
# Downloads the newest AllSet version (alphas included) from GitHub Releases
# and installs it into WoW Forever's AddOns folder on macOS, replacing any older copy.
#
# Usage:  bash install-allset-macos.sh
# It looks in /Applications, ~/Applications and on external drives. If WoW is elsewhere, set WOW_DIR:
#   WOW_DIR="/Volumes/Games/World of Warcraft" bash install-allset-macos.sh
# ALLSET_FORCE=1 reinstalls even when the newest version is already installed.
# It also turns on automatic updates (a launchd agent): "bash install-allset-macos.sh off" turns them off, "on" on.
set -euo pipefail

fail() { echo "Error: $*" >&2; exit 1; }

# The only place a download may come from: this repository's GitHub Releases, AllSet's zip or AllSet-Tests'.
DOWNLOAD_URL_PATTERN='^https://github\.com/holgua/wow-forever-addon-allset/releases/download/[0-9A-Za-z._-]+/AllSet(-Tests)?-[0-9A-Za-z._-]+-forever\.zip$'

# The folders add-on $1's zip may hold: its own, and in AllSet's AllSet_Bosses (the bosses' texts, which the game loads
# when needed; since 23 Dec 2026, a version before has none).
zip_folders() { if [ "$1" = AllSet ]; then echo "AllSet AllSet_Bosses"; else echo "$1"; fi; }
zip_may_hold() { local f; for f in $(zip_folders "$1"); do if [ "$f" = "$2" ]; then return 0; fi; done; return 1; }

# What an unpacked download may contain: the add-on's folders ($2: AllSet or AllSet-Tests), with plain add-on
# files. No links, no hidden files, nothing a computer would run outside the game.
check_package() {
  local dir="$1" addon="${2:-AllSet}" entry rel name
  [ -f "$dir/$addon/$addon.toc" ] || fail "The download doesn't contain $addon/$addon.toc. Nothing was changed."
  for entry in "$dir"/* "$dir"/.[!.]* "$dir"/..?*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    name=$(basename "$entry")
    zip_may_hold "$addon" "$name" || fail "The download contains something besides the $addon folder ($name). Nothing was changed."
    if [ -L "$entry" ]; then fail "The download contains a link ($name). Nothing was changed."; fi
    [ -f "$entry/$name.toc" ] || fail "The download doesn't contain $name/$name.toc. Nothing was changed."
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
  done < <(find "$dir" -mindepth 2 -print0)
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
  check_package "$ALLSET_CHECK_ONLY" "${ALLSET_CHECK_NAME:-AllSet}"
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
SCRIPT_VERSION=9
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

# Automatic updates (Holger, 8 Dec 2026: "make it so that /reload is the thing that triggers an update. no worries, if
# we lag one version behind"): after a tester runs this script once, a copy of it runs by itself a minute after the
# game saves its settings (/reload, logout, quit), and the next /reload loads what it installed: a launchd agent
# watching the saved-settings folders, nothing running in between. No run at sign-in (RunAtLoad until 8 Dec 2026). "off" turns it off and remembers that; "on" turns it
# on again.
AUTO_DIR="$HOME/Library/Application Support/AllSet"
AUTO_COPY="$AUTO_DIR/install-allset-macos.sh"
AUTO_OFF="$AUTO_DIR/automatic-updates-off"
AGENT_LABEL="com.github.holgua.allset-update"
AGENT="$HOME/Library/LaunchAgents/$AGENT_LABEL.plist"
AUTO_LOG="$HOME/Library/Logs/AllSet-update.log"
LAUNCHCTL="${ALLSET_LAUNCHCTL:-launchctl}"   # the tests use a stand-in that only logs
auto_mode="${1:-}"
case "$auto_mode" in on|off|"") ;; *) fail "Unknown option: $auto_mode. Use on or off (automatic updates), or nothing." ;; esac
[ -n "$auto_mode" ] || [ "${ALLSET_AUTO:-}" != off ] || auto_mode=off

auto_remove() {
  "$LAUNCHCTL" bootout "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1 || true
  rm -f "$AGENT" "$AUTO_COPY"
}
if [ "$auto_mode" = off ]; then
  auto_remove
  mkdir -p "$AUTO_DIR" && : > "$AUTO_OFF"
  echo "Automatic updates are off. To turn them on again: bash \"$0\" on"
  exit 0
fi
[ "$auto_mode" != on ] || rm -f "$AUTO_OFF"

xml() { local s="${1//&/&amp;}"; s="${s//</&lt;}"; printf '%s' "${s//>/&gt;}"; }

# Writes the agent and starts watching. Run at the end of a run by hand; a run the agent started leaves it as it is.
auto_setup() {
  [ -z "${ALLSET_AUTO_RUN:-}" ] || return 0
  if [ -e "$AUTO_OFF" ]; then echo "Automatic updates are off. To turn them on: bash \"$0\" on"; return 0; fi
  local self="${BASH_SOURCE[0]:-}" forever="$WOW_DIR/_forever_" watch="" d
  [ -n "$self" ] && [ -f "$self" ] || return 0
  mkdir -p "$AUTO_DIR" "$(dirname "$AGENT")" "$(dirname "$AUTO_LOG")" 2>/dev/null \
    || { echo "Note: Couldn't turn on automatic updates (no permission to write to $AUTO_DIR)."; return 0; }
  if ! [ "$self" -ef "$AUTO_COPY" ]; then cp "$self" "$AUTO_COPY.new" && mv -f "$AUTO_COPY.new" "$AUTO_COPY" || return 0; fi
  xattr -d com.apple.quarantine "$AUTO_COPY" >/dev/null 2>&1 || true
  # The game writes each account's saved settings into WTF/Account/<account>/SavedVariables when you log out, /reload
  # or quit. launchd sees a folder change when a file in it is added or replaced, not in subfolders: the folders that
  # are there now, and WTF and WTF/Account for a first login.
  for d in "$forever/WTF" "$forever/WTF/Account" "$forever"/WTF/Account/*/SavedVariables; do
    [ -d "$d" ] && watch="$watch    <string>$(xml "$d")</string>
"
  done
  cat > "$AGENT.new" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- Written by AllSet's install script: keeps AllSet up to date. Turn off with: bash "$(xml "$AUTO_COPY")" off -->
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$AGENT_LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$(xml "$AUTO_COPY")</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>ALLSET_AUTO_RUN</key>
    <string>1</string>
    <key>WOW_DIR</key>
    <string>$(xml "$WOW_DIR")</string>
  </dict>
  <key>WatchPaths</key>
  <array>
$watch  </array>
  <key>ProcessType</key>
  <string>Background</string>
  <key>StandardOutPath</key>
  <string>$(xml "$AUTO_LOG")</string>
  <key>StandardErrorPath</key>
  <string>$(xml "$AUTO_LOG")</string>
</dict>
</plist>
PLIST_EOF
  mv -f "$AGENT.new" "$AGENT"
  "$LAUNCHCTL" bootout "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1 || true
  if "$LAUNCHCTL" bootstrap "gui/$(id -u)" "$AGENT" >/dev/null 2>&1; then
    echo "Automatic updates are on: a minute after you type /reload or log out of WoW, AllSet updates itself; your next /reload loads the new version. To turn them off: bash \"$0\" off"
  else
    echo "Note: Couldn't turn on automatic updates (launchd refused). Run this script again for each new version."
  fi
}

# A run the agent started: wait a minute (the game may still be saving or loading a /reload), then install, trying again twice when GitHub can't be reached.
if [ -n "${ALLSET_AUTO_RUN:-}" ] && [ -z "${ALLSET_AUTO_TRY:-}" ]; then
  # An agent from a copy before 8 Dec 2026 also ran it at sign-in (RunAtLoad): drop that, the watch stays (Holger:
  # "will you clean that up?"). launchd reads it at the next sign-in. This copy has replaced the old one above, so
  # testers need to do nothing.
  if [ -f "$AGENT" ] && grep -q '<key>RunAtLoad</key>' "$AGENT"; then
    sed '/<key>RunAtLoad<\/key>/{N;d;}' "$AGENT" > "$AGENT.new" && mv -f "$AGENT.new" "$AGENT"
    echo "Automatic updates no longer run at sign-in, only after /reload or logout."
  fi
  if [ -f "$AUTO_LOG" ] && [ "$(wc -c < "$AUTO_LOG")" -gt 1000000 ]; then : > "$AUTO_LOG"; fi
  echo "$(date '+%Y-%m-%d %H:%M') Checking for a new AllSet version"
  for try in 1 2 3; do
    sleep "${ALLSET_AUTO_DELAY:-60}"
    code=0; ALLSET_AUTO_TRY=$try bash "${BASH_SOURCE[0]}" || code=$?
    [ "$code" -eq 3 ] || exit "$code"
  done
  exit 3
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
tests_version=""
if [ -f "$ADDONS/AllSet-Tests/AllSet-Tests.toc" ]; then
  tests_version=$(sed -n 's/^## Version: *//p' "$ADDONS/AllSet-Tests/AllSet-Tests.toc" | tr -d '\r')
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
    || { echo "Error: Couldn't reach GitHub to look for the newest version. Check your internet connection and try again." >&2; exit 3; }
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
# The zip at $1 into $2: prints its HTTP status
download_zip() {
  if [ -n "${ALLSET_DOWNLOAD_DIR:-}" ]; then
    # The tests only: a folder laid out as this repository's releases (<version>/<zip>), for a version whose zips
    # aren't on GitHub (AllSet-Tests' before its first release). The address was checked above; a tester never sets it.
    local f="$ALLSET_DOWNLOAD_DIR/${1#"https://github.com/$REPO/releases/download/"}"
    if [ -f "$f" ]; then cp "$f" "$2" && printf 200; else printf 404; fi
    return 0
  fi
  curl -sSL --proto '=https' --proto-redir '=https' --tlsv1.2 --connect-timeout 15 --max-time 300 --max-filesize 20000000 \
    -w '%{http_code}' "$1" -o "$2" 2>/dev/null
}

# Both add-ons of one version, every run (8 Dec 2026): AllSet and AllSet-Tests, the self test's add-on for testers.
# Each of their folders is staged next to the old copy, then all are swapped in, so a failure never leaves a part installed.
ADDON_NAMES="AllSet AllSet_Bosses AllSet-Tests"
cleanup() {
  local a
  rm -rf "$tmp"
  for a in $ADDON_NAMES; do
    rm -rf "$ADDONS/.$a-new.$$"
    if [ -e "$ADDONS/.$a-old.$$" ]; then
      if [ -e "$ADDONS/$a" ]; then rm -rf "$ADDONS/.$a-old.$$"; else mv "$ADDONS/.$a-old.$$" "$ADDONS/$a" 2>/dev/null || true; fi
    fi
  done
}
trap cleanup EXIT

# The zip of add-on $1 of version $2 into $tmp/$1.zip: prints its HTTP status (200, 404 ...)
download() {
  local url="https://github.com/$REPO/releases/download/$2/$1-$2-forever.zip"
  printf '%s' "$url" | grep -Eq "$DOWNLOAD_URL_PATTERN" \
    || fail "Refusing to download from an unexpected address: $url"
  download_zip "$url" "$tmp/$1.zip" \
    || fail "The download failed. Check your internet connection and try again. Nothing was changed."
}

# The highest version whose two downloads are both there. A version tagged a minute ago may still be uploading (its
# second zip comes a minute after the first); then the one before it is the newest.
new_version=""
for v in $versions; do
  # 198 is 198-alpha promoted, the same add-on: nothing to install when both are this version
  if [ -n "$old_version" ] && [ "${old_version%%-*}" = "${v%%-*}" ] && [ "${tests_version%%-*}" = "${v%%-*}" ] \
     && [ -z "${ALLSET_FORCE:-}" ]; then
    echo "AllSet $old_version is already installed and up to date."
    auto_setup
    exit 0
  fi
  status=$(download AllSet "$v")
  case "$status" in
    200) ;;
    404) rm -f "$tmp/AllSet.zip"; continue ;;
    *) fail "The download failed (HTTP $status). Try again later. Nothing was changed." ;;
  esac
  status=$(download AllSet-Tests "$v")
  case "$status" in
    200) new_version=$v; break ;;
    404) rm -f "$tmp/AllSet.zip" "$tmp/AllSet-Tests.zip" ;;       # not up yet: both or neither
    *) fail "The download failed (HTTP $status). Try again later. Nothing was changed." ;;
  esac
done
if [ -z "$new_version" ]; then
  if [ -n "$old_version" ]; then
    echo "AllSet $old_version stays: no newer version has both of its downloads on GitHub yet. Nothing was changed."
    auto_setup
    exit 0
  fi
  fail "Couldn't find an AllSet download on GitHub. Nothing was changed."
fi
echo "Downloaded AllSet-$new_version-forever.zip and AllSet-Tests-$new_version-forever.zip"

# Unpacks add-on $1's zip into $tmp/$1 and checks it
unpack() {
  local a="$1" names name
  if command -v unzip >/dev/null 2>&1; then
    # Look inside before unpacking: only paths under its own folders, no "..", no links.
    names=$(unzip -Z1 "$tmp/$a.zip" 2>/dev/null) || fail "The download is damaged. Try again. Nothing was changed."
    while IFS= read -r name; do
      zip_may_hold "$a" "${name%%/*}" || fail "The download contains something outside the $a folder ($name). Nothing was changed."
      case "$name" in *..*|*\\*) fail "The download contains an unsafe path ($name). Nothing was changed." ;; esac
    done <<< "$names"
    if unzip -Z "$tmp/$a.zip" 2>/dev/null | grep -q '^l'; then
      fail "The download contains a link. Nothing was changed."
    fi
    unzip -q "$tmp/$a.zip" -d "$tmp/$a" 2>/dev/null || fail "The download is damaged. Try again. Nothing was changed."
  elif command -v python3 >/dev/null 2>&1; then
    python3 -m zipfile -e "$tmp/$a.zip" "$tmp/$a" 2>/dev/null || fail "The download is damaged. Try again. Nothing was changed."
  else
    fail "Needs unzip or python3 to unpack the download. Install unzip and run again. Nothing was changed."
  fi
  check_package "$tmp/$a" "$a"
}
unpack AllSet
unpack AllSet-Tests

# Copy each folder next to its old copy first, then swap all; a failed swap puts every old copy back (all or none). A
# folder the new version doesn't have goes with the old one.
for z in AllSet AllSet-Tests; do
  for a in $(zip_folders "$z"); do
    [ -d "$tmp/$z/$a" ] || continue
    cp -R "$tmp/$z/$a" "$ADDONS/.$a-new.$$" 2>/dev/null \
      || fail "Couldn't copy the new version into $ADDONS. $NO_PERMISSION_HINT Nothing was changed."
  done
done
swapped=""
rollback() {
  local b
  for b in $swapped; do rm -rf "${ADDONS:?}/$b"; done
  for b in $ADDON_NAMES; do
    if [ -e "$ADDONS/.$b-old.$$" ] && [ ! -e "$ADDONS/$b" ]; then mv "$ADDONS/.$b-old.$$" "$ADDONS/$b" 2>/dev/null || true; fi
  done
}
for a in $ADDON_NAMES; do
  if [ -e "$ADDONS/$a" ]; then
    mv "$ADDONS/$a" "$ADDONS/.$a-old.$$" 2>/dev/null \
      || { rollback; fail "Couldn't replace $ADDONS/$a. $NO_PERMISSION_HINT Nothing was changed."; }
  fi
  [ -d "$ADDONS/.$a-new.$$" ] || continue
  mv "$ADDONS/.$a-new.$$" "$ADDONS/$a" 2>/dev/null \
    || { rollback; fail "Couldn't install into $ADDONS/$a. $NO_PERMISSION_HINT The old version was kept."; }
  swapped="$swapped $a"
done
for a in $ADDON_NAMES; do rm -rf "$ADDONS/.$a-old.$$"; done

if [ -n "$old_version" ]; then
  echo "Updated AllSet from $old_version to $new_version in $TARGET"
else
  echo "Installed AllSet $new_version in $TARGET"
fi
echo "Installed AllSet-Tests $new_version (the self test, /allset-tests) in $ADDONS/AllSet-Tests"
auto_setup
