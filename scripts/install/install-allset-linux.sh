#!/bin/bash
# Downloads the newest AllSet version (alphas included) from GitHub Releases and installs it into
# WoW Forever's AddOns folder on Linux (Wine, Lutris, Steam/Proton, Bottles), replacing any older copy.
#
# Usage:  bash install-allset-linux.sh   (needs curl or wget; Linux Mint and Ubuntu come with wget)
# It looks for WoW in the usual Wine prefixes. If yours is elsewhere, set WOW_DIR to the
# "World of Warcraft" folder:
#   WOW_DIR="$HOME/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft" bash install-allset-linux.sh
# ALLSET_FORCE=1 reinstalls even when the newest version is already installed.
# It also turns on automatic updates (systemd user units): "bash install-allset-linux.sh off" turns them off, "on" on.
# Started with "sh install-allset-linux.sh" (dash on Mint and Ubuntu): run it again with bash.
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi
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

# Downloads use curl when it's there, otherwise wget (Linux Mint and Ubuntu have wget but not always curl).
# Both only over https with TLS 1.2 or newer, redirects included.
DOWNLOADER=""
case "${ALLSET_DOWNLOADER:-}" in
  curl|wget) DOWNLOADER="$ALLSET_DOWNLOADER" ;;   # the tests force one
  none) ;;                                        # or neither
  *) if command -v curl >/dev/null 2>&1; then DOWNLOADER=curl
     elif command -v wget >/dev/null 2>&1; then DOWNLOADER=wget
     fi ;;
esac

# fetch <url> <file> [timeout] [max bytes] [header]: saves the answer in <file> and prints its HTTP status.
# Fails (without printing a status) when there is no answer at all.
fetch() {
  local url="$1" out="$2" timeout="${3:-60}" max="${4:-}" header="${5:-}" log code status
  case "$url" in https://*) ;; *) return 1 ;; esac
  if [ "$DOWNLOADER" = curl ]; then
    curl -sSL --proto '=https' --proto-redir '=https' --tlsv1.2 --connect-timeout 15 --max-time "$timeout" \
      ${max:+--max-filesize "$max"} ${header:+-H "$header"} -w '%{http_code}' "$url" -o "$out" 2>/dev/null
    return
  fi
  log=$(mktemp)
  code=0
  wget --no-verbose --server-response --https-only --secure-protocol=TLSv1_2 --timeout=15 --tries=1 --max-redirect=10 \
    ${header:+--header="$header"} -O "$out" "$url" 2>"$log" || code=$?
  # wget follows any redirect: refuse the answer if one left https.
  if grep -iE '^ *location: *' "$log" | grep -viqE '^ *location: *(https://|/)'; then rm -f "$log"; return 1; fi
  status=$(sed -n 's/^ *HTTP\/[0-9.]* \([0-9][0-9][0-9]\).*/\1/p' "$log" | tail -1)
  rm -f "$log"
  # 0: done; 8: the server answered with an error, which the caller reads from the status.
  { [ "$code" -eq 0 ] || [ "$code" -eq 8 ]; } && [ -n "$status" ] || return 1
  if [ -n "$max" ] && [ -f "$out" ] && [ "$(wc -c < "$out")" -gt "$max" ]; then return 1; fi
  printf '%s' "$status"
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
SCRIPT_URL="https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-linux.sh"
[ -n "$DOWNLOADER" ] || fail "Needs curl or wget to download AllSet. Install one (sudo apt install curl) and run again. Nothing was changed."
if [ -n "${ALLSET_LATEST_SCRIPT_FILE:-}" ]; then
  latest_script=$(cat "$ALLSET_LATEST_SCRIPT_FILE")   # the tests use a saved copy
else
  latest_script=""
  script_tmp=$(mktemp)
  if [ "$(fetch "$SCRIPT_URL" "$script_tmp" 20 || true)" = 200 ]; then latest_script=$(cat "$script_tmp"); fi
  rm -f "$script_tmp"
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
  echo "In the browser, right-click that link and choose Save Link As (or open it and press Ctrl+S), save it to Downloads in place of this copy, then run it as before: bash ~/Downloads/install-allset-linux.sh" >&2
  exit 1
fi
shopt -s nullglob

# Automatic updates (Holger, 8 Dec 2026: "make it so that /reload is the thing that triggers an update. no worries, if
# we lag one version behind"): after a tester runs this script once, a copy of it runs by itself a minute after the
# game saves its settings (/reload, logout, quit), and the next /reload loads what it installed: a systemd path unit
# watching the saved-settings folders starts a service, nothing running in between. No run at sign-in (until 8 Dec 2026). "off" turns it off and
# remembers that; "on" turns it on again.
AUTO_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/AllSet"
AUTO_COPY="$AUTO_DIR/install-allset-linux.sh"
AUTO_OFF="$AUTO_DIR/automatic-updates-off"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
UNIT=allset-update
SYSTEMCTL="${ALLSET_SYSTEMCTL:-systemctl}"   # the tests use a stand-in that only logs
auto_mode="${1:-}"
case "$auto_mode" in on|off|"") ;; *) fail "Unknown option: $auto_mode. Use on or off (automatic updates), or nothing." ;; esac
[ -n "$auto_mode" ] || [ "${ALLSET_AUTO:-}" != off ] || auto_mode=off

auto_remove() {
  "$SYSTEMCTL" --user disable --now "$UNIT.path" "$UNIT.service" >/dev/null 2>&1 || true
  rm -f "$UNIT_DIR/$UNIT.path" "$UNIT_DIR/$UNIT.service" "$AUTO_COPY"
  "$SYSTEMCTL" --user daemon-reload >/dev/null 2>&1 || true
}
if [ "$auto_mode" = off ]; then
  auto_remove
  mkdir -p "$AUTO_DIR" && : > "$AUTO_OFF"
  echo "Automatic updates are off. To turn them on again: bash \"$0\" on"
  exit 0
fi
[ "$auto_mode" != on ] || rm -f "$AUTO_OFF"

# A path inside a systemd unit: % is a specifier, so %%.
unit_path() { printf '%s' "${1//%/%%}"; }
unit_quoted() { local p; p=$(unit_path "$1"); p=${p//\\/\\\\}; printf '"%s"' "${p//\"/\\\"}"; }

# Writes the units and starts watching. Run at the end of a run by hand; a run the units started leaves them as they are.
auto_setup() {
  [ -z "${ALLSET_AUTO_RUN:-}" ] || return 0
  if [ -e "$AUTO_OFF" ]; then echo "Automatic updates are off. To turn them on: bash \"$0\" on"; return 0; fi
  local self="${BASH_SOURCE[0]:-}" forever="$WOW_DIR/_forever_" watch=() d
  if ! "$SYSTEMCTL" --user show-environment >/dev/null 2>&1; then
    echo "Note: Automatic updates need systemd, which this system doesn't run for you. Run this script again for each new version."
    return 0
  fi
  [ -n "$self" ] && [ -f "$self" ] || return 0
  mkdir -p "$AUTO_DIR" "$UNIT_DIR" 2>/dev/null || { echo "Note: Couldn't turn on automatic updates (no permission to write to $AUTO_DIR)."; return 0; }
  if ! [ "$self" -ef "$AUTO_COPY" ]; then cp "$self" "$AUTO_COPY.new" && mv -f "$AUTO_COPY.new" "$AUTO_COPY" || return 0; fi
  # The game writes each account's saved settings into WTF/Account/<account>/SavedVariables when you log out, /reload
  # or quit. Not recursive, so the folders that are there now, and WTF and WTF/Account for a first login.
  for d in "$forever/WTF" "$forever/WTF/Account" "$forever"/WTF/Account/*/SavedVariables; do
    [ -d "$d" ] && watch+=("PathChanged=$(unit_path "$d")")
  done
  [ ${#watch[@]} -gt 0 ] || watch=("PathChanged=$(unit_path "$forever/WTF")")
  cat > "$UNIT_DIR/$UNIT.service" <<UNIT_EOF
# Written by AllSet's install script: keeps AllSet up to date. Turn off with: bash $AUTO_COPY off
[Unit]
Description=Keep the AllSet add-on up to date

[Service]
Type=oneshot
TimeoutStartSec=20min
Environment=ALLSET_AUTO_RUN=1
Environment=$(unit_quoted "WOW_DIR=$WOW_DIR")
ExecStart=/bin/bash $(unit_quoted "$AUTO_COPY")
UNIT_EOF
  { echo "# Written by AllSet's install script: updates AllSet after WoW Forever saves its settings."
    echo "[Path]"
    printf '%s\n' "${watch[@]}"
    echo "Unit=$UNIT.service"
    echo
    echo "[Install]"
    echo "WantedBy=default.target"
  } > "$UNIT_DIR/$UNIT.path"
  # The service only runs when the path unit starts it; one enabled at sign-in by a copy from before is turned off.
  "$SYSTEMCTL" --user disable "$UNIT.service" >/dev/null 2>&1 || true
  if "$SYSTEMCTL" --user daemon-reload >/dev/null 2>&1 \
     && "$SYSTEMCTL" --user enable "$UNIT.path" >/dev/null 2>&1 && "$SYSTEMCTL" --user restart "$UNIT.path" >/dev/null 2>&1; then
    echo "Automatic updates are on: a minute after you type /reload or log out of WoW, AllSet updates itself; your next /reload loads the new version. To turn them off: bash \"$0\" off"
  else
    echo "Note: Couldn't turn on automatic updates (systemd refused). Run this script again for each new version."
  fi
}

# A run the path unit started: wait a minute (the game may still be saving or loading a /reload), then install, trying again twice when GitHub can't be reached.
if [ -n "${ALLSET_AUTO_RUN:-}" ] && [ -z "${ALLSET_AUTO_TRY:-}" ]; then
  # Units from a copy before 8 Dec 2026 also ran it at sign-in: drop that, the watch stays (Holger: "will you clean
  # that up?"). This copy has replaced the old one above, so testers need to do nothing.
  if [ -f "$UNIT_DIR/$UNIT.service" ] && grep -q '^WantedBy=' "$UNIT_DIR/$UNIT.service"; then
    sed '/^\[Install\]$/,$d' "$UNIT_DIR/$UNIT.service" > "$UNIT_DIR/$UNIT.service.new" && mv -f "$UNIT_DIR/$UNIT.service.new" "$UNIT_DIR/$UNIT.service"
    "$SYSTEMCTL" --user disable "$UNIT.service" >/dev/null 2>&1 || true
    "$SYSTEMCTL" --user daemon-reload >/dev/null 2>&1 || true
    echo "Automatic updates no longer run at sign-in, only after /reload or logout."
  fi
  echo "$(date '+%Y-%m-%d %H:%M') Checking for a new AllSet version"
  for try in 1 2 3; do
    sleep "${ALLSET_AUTO_DELAY:-60}"
    code=0; ALLSET_AUTO_TRY=$try bash "${BASH_SOURCE[0]}" || code=$?
    [ "$code" -eq 3 ] || exit "$code"
  done
  exit 3
fi

REPO="holgua/wow-forever-addon-allset"
GAME_PROCESS="wow.*\.exe"
NO_PERMISSION_HINT="Check the folder's owner and permissions (ls -ld), or run the script as the user who owns the Wine prefix."
WOW_SUBDIR="drive_c/Program Files (x86)/World of Warcraft"

# Wine prefixes where WoW is usually installed on Linux (Mint, Ubuntu and others).
wine_prefixes() {
  local steam lib
  printf '%s\n' "$HOME/.wine" "$HOME"/Games/* "$HOME"/Games/Heroic/Prefixes/*/* "$HOME"/Faugus/* \
    "$HOME"/.PlayOnLinux/wineprefix/* \
    "$HOME"/.local/share/bottles/bottles/* "$HOME"/.var/app/com.usebottles.bottles/data/bottles/bottles/*
  # Steam/Proton: the Steam folder (deb package, other packages, Flatpak) and every library it knows, on any drive.
  for steam in "$HOME/.local/share/Steam" "$HOME/.steam/steam" "$HOME/.steam/debian-installation" \
    "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam" "$HOME/.var/app/com.valvesoftware.Steam/data/Steam"; do
    [ -d "$steam/steamapps" ] || continue
    printf '%s\n' "$steam"/steamapps/compatdata/*/pfx
    for lib in "$steam/steamapps/libraryfolders.vdf" "$steam/config/libraryfolders.vdf"; do
      [ -f "$lib" ] || continue
      sed -n 's/^[[:space:]]*"path"[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p' "$lib" | while IFS= read -r lib; do
        printf '%s\n' "$lib"/steamapps/compatdata/*/pfx
      done
    done
  done
}

if [ -z "${WOW_DIR:-}" ]; then
  found=()
  while IFS= read -r prefix; do
    for candidate in "$prefix/$WOW_SUBDIR" "$prefix/drive_c/Program Files/World of Warcraft"; do
      [ -d "$candidate/_forever_" ] || continue
      dup=""
      for f in ${found[@]+"${found[@]}"}; do [ "$f" -ef "$candidate" ] && dup=1; done
      [ -n "$dup" ] || found+=("$candidate")
    done
  done < <(wine_prefixes)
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
auth=""
# Only GitHub's own test machines send a token, and only to GitHub; a token in a tester's environment is never used.
if [ "${GITHUB_ACTIONS:-}" = "true" ] && [ -n "${GITHUB_TOKEN:-}" ] && [ "$tags_url" = "$official_api" ]; then
  auth="Authorization: Bearer $GITHUB_TOKEN"
fi
tmp=$(mktemp -d)
if [ -n "${ALLSET_TAGS_FILE:-}" ]; then
  # The tests read a saved tag list instead; downloads still come only from this repository.
  cp "$ALLSET_TAGS_FILE" "$tmp/tags.json"
  status=200
else
  status=$(fetch "$tags_url" "$tmp/tags.json" 60 "" "$auth") \
    || { rm -rf "$tmp"; echo "Error: Couldn't reach GitHub to look for the newest version. Check your internet connection and try again." >&2; exit 3; }
fi
case "$status" in
  200) ;;
  403|429) rm -rf "$tmp"; fail "GitHub is refusing to answer for now: too many requests from your network in the last hour. Try again later." ;;
  *) rm -rf "$tmp"; fail "GitHub answered with an error (HTTP $status) when asked for the newest version. Try again later." ;;
esac
versions=$(list_versions < "$tmp/tags.json" | head -5 || true)
[ -n "$versions" ] || { rm -rf "$tmp"; fail "Couldn't find an AllSet version on GitHub."; }

# The zip at $1 into $2: prints its HTTP status
download_zip() {
  if [ -n "${ALLSET_DOWNLOAD_DIR:-}" ]; then
    # The tests only: a folder laid out as this repository's releases (<version>/<zip>), for a version whose zips
    # aren't on GitHub (AllSet-Tests' before its first release). The address was checked above; a tester never sets it.
    local f="$ALLSET_DOWNLOAD_DIR/${1#"https://github.com/$REPO/releases/download/"}"
    if [ -f "$f" ]; then cp "$f" "$2" && printf 200; else printf 404; fi
    return 0
  fi
  fetch "$1" "$2" 300 20000000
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
