#!/bin/bash
# Checks an install script (macOS or Linux) against a mock WoW Forever folder.
# Usage: bash scripts/install/tests/test-unix.sh scripts/install/install-allset-macos.sh
# Run by the "Install scripts" workflow; needs network access to GitHub.
set -uo pipefail

src="$1"
work=$(mktemp -d)
failures=0
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1"; failures=$((failures + 1)); }

# Run the script from an unusual place: a folder with spaces and an apostrophe, and another working directory.
scripts="$work/Holger's Down loads"
mkdir -p "$scripts" "$work/elsewhere"
cp "$src" "$scripts/install.sh"
run() { (cd "$work/elsewhere" && bash "$scripts/install.sh") > "$work/out.txt" 2>&1; code=$?; cat "$work/out.txt"; return $code; }
out_has() { grep -q "$1" "$work/out.txt"; }

export WOW_DIR="$work/World of Warcraft"
addons="$WOW_DIR/_forever_/Interface/AddOns"
mkdir -p "$WOW_DIR/_forever_"

run && out_has "Installed AllSet" && [ -f "$addons/AllSet/AllSet.toc" ] \
  && pass "fresh install (AddOns folder created)" || fail "fresh install"

# The newest version is the highest version tag, not what GitHub's release list says (it lists 0.9 before 0.10,
# and once left out 0.20-alpha for more than 15 minutes after it was published).
auth=(); [ -n "${GITHUB_TOKEN:-}" ] && auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
tags_api="https://api.github.com/repos/holgua/wow-forever-addon-allset/git/matching-refs/tags"
if command -v curl >/dev/null 2>&1; then curl -fsSL ${auth[@]+"${auth[@]}"} "$tags_api" > "$work/tags.json"
else wget -q ${GITHUB_TOKEN:+--header="Authorization: Bearer $GITHUB_TOKEN"} -O "$work/tags.json" "$tags_api"; fi   # Linux Mint without curl
# A release whose zip is still uploading doesn't count: the script rightly installs the one before it
# (a merge to main during this run once failed the test with "got 0.57-alpha, newest 0.58-alpha").
has_zip() {
  local url="https://github.com/holgua/wow-forever-addon-allset/releases/download/$1/AllSet-$1-forever.zip"
  if command -v curl >/dev/null 2>&1; then curl -fsIL -o /dev/null "$url"; else wget -q --spider "$url"; fi
}
newest=""
# 0.N-alpha until 5 Dec 2026, then one number (128-alpha, 140-beta, 150), each above every 0.N; 198 above 198-beta above
# 198-alpha (a promoted version keeps its number, 7 Dec 2026).
for tag in $(grep -Eo '"refs/tags/[0-9]+(\.[0-9]+)?(-[a-z]+)?"' "$work/tags.json" | tr -d '"' | sed 's|refs/tags/||' \
  | awk '{ n = split($0, p, /[.-]/); minor = ($0 ~ /^[0-9]+\./) ? p[2] : 0; r = ($0 ~ /-alpha$/) ? 0 : ($0 ~ /-/) ? 1 : 2
           printf "%d %d %d %s\n", p[1], minor, r, $0 }' \
  | sort -k1,1nr -k2,2nr -k3,3nr | head -3 | cut -d' ' -f4); do
  if has_zip "$tag"; then newest="$tag"; break; fi
done
installed=$(sed -n 's/^## Version: //p' "$addons/AllSet/AllSet.toc" | tr -d '\r')
[ -n "$newest" ] && [ "$installed" = "$newest" ] \
  && pass "installs the highest version ($installed)" || fail "installs the highest version (got $installed, newest with a zip $newest)"

run && out_has "already installed and up to date" \
  && pass "same version: nothing to do" || fail "same version"
# The same number with another label is the same add-on (a promoted version): nothing to do either
case "$installed" in *-alpha) twin="${installed%%-*}-beta" ;; *) twin="${installed%%-*}-alpha" ;; esac
sed -i.bak "s/^## Version: .*/## Version: $twin/" "$addons/AllSet/AllSet.toc" && rm -f "$addons/AllSet/AllSet.toc.bak"
run && out_has "AllSet $twin is already installed and up to date" \
  && pass "same number, other label ($twin): nothing to do" || fail "same number, other label ($twin)"

sed -i.bak 's/^## Version: .*/## Version: 0.1/' "$addons/AllSet/AllSet.toc" && rm -f "$addons/AllSet/AllSet.toc.bak"
touch "$addons/AllSet/Old.lua"
run && out_has "Updated AllSet from 0.1 to" && [ ! -e "$addons/AllSet/Old.lua" ] \
  && [ -z "$(ls -A "$addons" | grep -v '^AllSet$')" ] \
  && pass "older version replaced, no leftovers" || fail "older version replaced"

ALLSET_RELEASES_URL="http://127.0.0.1:9/" run; code=$?
[ $code -ne 0 ] && out_has "Couldn't reach GitHub" && [ -f "$addons/AllSet/AllSet.toc" ] \
  && pass "offline: clear error, install kept" || fail "offline"

if [ "$(id -u)" -ne 0 ]; then
  chmod a-w "$addons"
  ALLSET_FORCE=1 run; code=$?
  chmod u+w "$addons"
  [ $code -ne 0 ] && out_has "No permission to write" && [ -f "$addons/AllSet/AllSet.toc" ] \
    && pass "not writable: clear error, install kept" || fail "not writable"
else
  echo "SKIP not writable (running as root)"
fi

WOW_DIR="$work/nothing" run; code=$?
[ $code -ne 0 ] && out_has "WoW Forever not found" \
  && pass "no WoW: clear error" || fail "no WoW"

# macOS: finds WoW in ~/Applications without WOW_DIR, and asks which one when there are two.
case "$src" in *macos*)
  if [ ! -e "/Applications/World of Warcraft" ]; then
    home="$work/home"; mkdir -p "$home/Applications/World of Warcraft/_forever_"
    (unset WOW_DIR; HOME="$home" run); code=$?
    [ $code -eq 0 ] && [ -f "$home/Applications/World of Warcraft/_forever_/Interface/AddOns/AllSet/AllSet.toc" ] \
      && pass "macOS: finds WoW in ~/Applications" || fail "macOS: finds WoW in ~/Applications"
  else
    echo "SKIP macOS ~/Applications (this machine has /Applications/World of Warcraft)"
  fi ;;
esac

# Only https sources: a file:// address is refused like a dead one.
printf '[{"assets":[{"browser_download_url":"file:///tmp/AllSet-9.9-forever.zip"}]}]' > "$work/fake.json"
ALLSET_RELEASES_URL="file://$work/fake.json" ALLSET_FORCE=1 run; code=$?
[ $code -ne 0 ] && out_has "Couldn't reach GitHub" && pass "non-https release list refused" || fail "non-https release list"

# Version choice on saved tag lists, in GitHub's order (0.10 before 0.2 before 0.20 before 0.9), with 1.x versions
# with and without a channel, other tags, and both compact and indented JSON.
tags() { printf '['; sep=""; for t in "$@"; do printf '%s{"ref":"refs/tags/%s","object":{"type":"commit"}}' "$sep" "$t"; sep=","; done; printf ']'; }
pick() { printf '%s' "$1" > "$work/picks.json"; ALLSET_PICK_ONLY="$work/picks.json" run >/dev/null; tr -d '\r' < "$work/out.txt" | head -1; }
list=$(tags 0.10-alpha 0.19-alpha 0.2-alpha 0.20-alpha 0.9-alpha)
[ "$(pick "$list")" = "0.20-alpha" ] && pass "picks 0.20-alpha over 0.19 and 0.9" || fail "picks 0.20-alpha (got $(pick "$list"))"
list=$(tags 0.99-alpha 1.0-beta 1.10 1.2-beta 1.9 v2-test nightly)
[ "$(pick "$list")" = "1.10" ] && pass "picks 1.10 over 1.9 and 0.99-alpha" || fail "picks 1.10 (got $(pick "$list"))"
indented=$(printf '%s' "$list" | python3 -m json.tool 2>/dev/null || printf '%s' "$list")
[ "$(pick "$indented")" = "1.10" ] && pass "reads indented tag lists" || fail "reads indented tag lists"
[ -z "$(pick "$(tags nightly)")" ] && pass "no version tag: picks nothing" || fail "no version tag"
# Single numbers since 5 Dec 2026 (125-alpha, 140-beta, 150): each newer than every 0.N version before it.
list=$(tags 0.124-alpha 0.99-alpha 125-alpha 126-beta 127 9-alpha nightly)
[ "$(pick "$list")" = "127" ] && pass "picks 127 over 126-beta and 0.124-alpha" || fail "picks 127 (got $(pick "$list"))"
list=$(tags 0.124-alpha 0.125-alpha 125-alpha)
[ "$(pick "$list")" = "125-alpha" ] && pass "picks 125-alpha over 0.125-alpha" || fail "picks 125-alpha (got $(pick "$list"))"
# A promoted version keeps its number (Holger, 7 Dec 2026): 198 is newer than 198-beta, which is newer than 198-alpha.
list=$(tags 197-alpha 198-alpha 198-beta)
[ "$(pick "$list")" = "198-beta" ] && pass "picks 198-beta over 198-alpha" || fail "picks 198-beta (got $(pick "$list"))"
list=$(tags 198-beta 198 198-alpha 197)
[ "$(pick "$list")" = "198" ] && pass "picks 198 over 198-beta and 198-alpha" || fail "picks 198 (got $(pick "$list"))"

# A version tagged a moment ago whose download isn't there yet: installs the one before it.
real=$(sed -n 's/^## Version: //p' "$addons/AllSet/AllSet.toc" | tr -d '\r')
tags 99.0-alpha 98.0-alpha "$real" > "$work/future.json"
ALLSET_TAGS_FILE="$work/future.json" ALLSET_FORCE=1 run; code=$?
[ $code -eq 0 ] && out_has "Downloaded AllSet-$real-forever.zip" \
  && pass "newest tag still uploading: installs $real" || fail "newest tag still uploading"
tags 99.0-alpha > "$work/future.json"
ALLSET_TAGS_FILE="$work/future.json" ALLSET_FORCE=1 run; code=$?
[ $code -ne 0 ] && out_has "Couldn't find an AllSet download" && [ -f "$addons/AllSet/AllSet.toc" ] \
  && pass "no download for any tag: clear error, install kept" || fail "no download for any tag"

# An outdated copy replaces itself with the newest copy and runs it; a copy that isn't a whole script doesn't
# replace it: it stops, links the new one and says how to save it. A current copy carries on.
sed 's/^SCRIPT_VERSION=[0-9]*$/SCRIPT_VERSION=999/' "$src" > "$work/newer.sh"
ALLSET_LATEST_SCRIPT_FILE="$work/newer.sh" ALLSET_FORCE=1 run; code=$?
[ $code -eq 0 ] && out_has "Updated this install script to its newest copy (version 999)" && grep -qx 'SCRIPT_VERSION=999' "$scripts/install.sh" \
  && [ "$(grep -c 'Updated this install script' "$work/out.txt")" = 1 ] && out_has "AllSet" && [ -z "$(ls -A "$scripts" | grep -v '^install.sh$')" ] \
  && pass "outdated script: replaces itself with the newest copy and runs it, once" || fail "outdated script: replaces itself"
cp "$src" "$scripts/install.sh"
printf '#!/bin/bash\nSCRIPT_VERSION=999\n' > "$work/stub.sh"
ALLSET_LATEST_SCRIPT_FILE="$work/stub.sh" ALLSET_FORCE=1 run; code=$?
[ $code -ne 0 ] && out_has "out of date" && out_has "raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-" \
  && out_has "Save Link As" && cmp -s "$src" "$scripts/install.sh" && [ -f "$addons/AllSet/AllSet.toc" ] \
  && pass "not a whole script: kept this copy, links the new one and how to save it" || fail "outdated script, not a whole copy"
chmod a-w "$scripts"
ALLSET_LATEST_SCRIPT_FILE="$work/newer.sh" ALLSET_FORCE=1 run; code=$?
chmod u+w "$scripts"
if [ "$(id -u)" = 0 ]; then pass "read-only folder: skipped as root"
else [ $code -ne 0 ] && out_has "Save Link As" && cmp -s "$src" "$scripts/install.sh" \
  && pass "read-only folder: kept this copy, says how to download the new one" || fail "outdated script, read-only folder"; fi
ALLSET_LATEST_SCRIPT_FILE="$scripts/install.sh" run; code=$?
[ $code -eq 0 ] && ! out_has "out of date" && pass "current script: carries on" || fail "current script"

# Linux: Linux Mint and Ubuntu may have wget but not curl, start scripts with sh (dash), and keep WoW in many Wine prefixes.
case "$src" in *linux*)
  tags "$real" > "$work/current.json"
  if command -v wget >/dev/null 2>&1; then
    rm -rf "$addons/AllSet"
    ALLSET_DOWNLOADER=wget run && out_has "Installed AllSet" && [ -f "$addons/AllSet/AllSet.toc" ] \
      && pass "wget only: fresh install" || fail "wget only: fresh install"
    ALLSET_DOWNLOADER=wget run && out_has "already installed and up to date" \
      && pass "wget only: same version" || fail "wget only: same version"
    ALLSET_DOWNLOADER=wget ALLSET_RELEASES_URL="http://127.0.0.1:9/" run; code=$?
    [ $code -ne 0 ] && out_has "Couldn't reach GitHub" && [ -f "$addons/AllSet/AllSet.toc" ] \
      && pass "wget only: offline, clear error" || fail "wget only: offline"
    ALLSET_DOWNLOADER=wget ALLSET_RELEASES_URL="https://127.0.0.1:9/" run; code=$?
    [ $code -ne 0 ] && out_has "Couldn't reach GitHub" && pass "wget only: no answer, clear error" || fail "wget only: no answer"
    tags 99.0-alpha "$real" > "$work/future.json"
    ALLSET_DOWNLOADER=wget ALLSET_TAGS_FILE="$work/future.json" ALLSET_FORCE=1 run; code=$?
    [ $code -eq 0 ] && out_has "Downloaded AllSet-$real-forever.zip" \
      && pass "wget only: newest tag still uploading" || fail "wget only: newest tag still uploading"
  else
    echo "SKIP wget only (no wget on this machine)"
  fi
  ALLSET_DOWNLOADER=none run; code=$?
  [ $code -ne 0 ] && out_has "Needs curl or wget" && pass "neither curl nor wget: clear error" || fail "neither curl nor wget"
  (cd "$work/elsewhere" && sh "$scripts/install.sh") > "$work/out.txt" 2>&1; code=$?
  [ $code -eq 0 ] && out_has "already installed and up to date" && pass "started with sh: runs with bash" || fail "started with sh"

  # Finds WoW by itself in each usual place, and only there.
  sub="drive_c/Program Files (x86)/World of Warcraft"
  for place in \
    ".wine/$sub" \
    "Games/battlenet/$sub" \
    "Games/Heroic/Prefixes/default/Battle.net/$sub" \
    ".local/share/Steam/steamapps/compatdata/123/pfx/$sub" \
    ".steam/debian-installation/steamapps/compatdata/123/pfx/$sub" \
    ".var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/compatdata/123/pfx/$sub" \
    ".local/share/bottles/bottles/Battle-net/$sub" \
    ".var/app/com.usebottles.bottles/data/bottles/bottles/Battle-net/$sub" \
    ".PlayOnLinux/wineprefix/BattleNet/$sub" \
    "Games/battlenet/drive_c/Program Files/World of Warcraft" \
    "library:/second drive/SteamLibrary/steamapps/compatdata/123/pfx/$sub"; do   # a Steam library on another drive
    home="$work/home"; rm -rf "$home" "$work/second drive"; mkdir -p "$home"
    case "$place" in
      library:*)
        mkdir -p "$home/.local/share/Steam/steamapps"
        printf '"libraryfolders"\n{\n\t"0"\n\t{\n\t\t"path"\t\t"%s"\n\t}\n\t"1"\n\t{\n\t\t"path"\t\t"%s"\n\t}\n}\n' \
          "$home/.local/share/Steam" "$work/second drive/SteamLibrary" > "$home/.local/share/Steam/steamapps/libraryfolders.vdf"
        game="$work${place#library:}" ;;
      *) game="$home/$place" ;;
    esac
    mkdir -p "$game/_forever_"
    (unset WOW_DIR; HOME="$home" ALLSET_TAGS_FILE="$work/current.json" run) >/dev/null; code=$?
    where="~/$place"; case "$place" in library:*) where="a Steam library on another drive" ;; esac
    [ $code -eq 0 ] && [ -f "$game/_forever_/Interface/AddOns/AllSet/AllSet.toc" ] \
      && pass "finds WoW in $where" || { cat "$work/out.txt"; fail "finds WoW in $where"; }
  done
  # Steam's usual symlinks (~/.steam/steam to the real Steam folder) don't count as a second place.
  home="$work/home"; rm -rf "$home"; mkdir -p "$home/.local/share/Steam/steamapps/compatdata/1/pfx/$sub/_forever_" "$home/.steam"
  ln -s "$home/.local/share/Steam" "$home/.steam/steam"
  (unset WOW_DIR; HOME="$home" ALLSET_TAGS_FILE="$work/current.json" run) >/dev/null; code=$?
  [ $code -eq 0 ] && ! out_has "more than one place" && pass "Steam symlink: one place" || fail "Steam symlink: one place"
  mkdir -p "$home/.wine/$sub/_forever_"
  (unset WOW_DIR; HOME="$home" ALLSET_TAGS_FILE="$work/current.json" run) >/dev/null; code=$?
  [ $code -ne 0 ] && out_has "more than one place" && pass "two prefixes: asks which one" || fail "two prefixes: asks which one"
  rm -rf "$home" "$work/second drive" ;;
esac

# Package checks on unpacked folders: the real release passes, tampered ones don't.
pkg() { rm -rf "$work/pkg"; mkdir -p "$work/pkg"; cp -R "$addons/AllSet" "$work/pkg/AllSet"; }
check() { ALLSET_CHECK_ONLY="$work/pkg" run; }
pkg; check && out_has "Package OK" && pass "package check: real release passes" || fail "package check: real release"
pkg; mkdir -p "$work/pkg/AllSet/Media"; touch "$work/pkg/AllSet/Media/AllSet.tga"
check && out_has "Package OK" && pass "package check: Media/AllSet.tga accepted" || fail "package check: Media/AllSet.tga"
pkg; ln -s /etc/hosts "$work/pkg/AllSet/Evil.lua"
check; [ $? -ne 0 ] && out_has "contains a link" && pass "package check: link refused" || fail "package check: link"
pkg; touch "$work/pkg/AllSet/run.command"
check; [ $? -ne 0 ] && out_has "never ships" && pass "package check: unexpected file type refused" || fail "package check: unexpected file type"
pkg; touch "$work/pkg/AllSet/.hidden"
check; [ $? -ne 0 ] && out_has "hidden file" && pass "package check: hidden file refused" || fail "package check: hidden file"
pkg; mkdir -p "$work/pkg/Other"
check; [ $? -ne 0 ] && out_has "besides the AllSet folder" && pass "package check: extra folder refused" || fail "package check: extra folder"

chmod -R u+w "$work"; rm -rf "$work"
echo "$failures failed"
[ $failures -eq 0 ]
