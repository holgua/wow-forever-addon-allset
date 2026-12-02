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

# The newest version is the highest number, not the first one GitHub lists (it lists 0.9 before 0.10).
auth=(); [ -n "${GITHUB_TOKEN:-}" ] && auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
newest=$(curl -fsSL ${auth[@]+"${auth[@]}"} "https://api.github.com/repos/holgua/wow-forever-addon-allset/releases?per_page=100" \
  | grep -o '"tag_name": *"[^"]*"' | sed 's/.*"\([^"]*\)"$/\1/' | sort -t. -k1,1n -k2,2n | tail -1)
installed=$(sed -n 's/^## Version: //p' "$addons/AllSet/AllSet.toc" | tr -d '\r')
[ -n "$newest" ] && [ "$installed" = "$newest" ] \
  && pass "installs the highest version ($installed)" || fail "installs the highest version (got $installed, newest $newest)"

run && out_has "already installed and up to date" \
  && pass "same version: nothing to do" || fail "same version"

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

# Version choice on saved release lists, in GitHub's order (0.9 before 0.10), with 1.x versions with and
# without a channel, other files beside the zip, and both compact and indented JSON.
dl="https://github.com/holgua/wow-forever-addon-allset/releases/download"
rel() { printf '{"tag_name":"%s","prerelease":true,"assets":[{"name":"release.json","browser_download_url":"%s/%s/release.json"},{"name":"AllSet-%s-forever.zip","browser_download_url":"%s/%s/AllSet-%s-forever.zip"}]}' "$1" "$dl" "$1" "$1" "$dl" "$1" "$1"; }
pick() { printf '%s' "$1" > "$work/releases.json"; ALLSET_PICK_ONLY="$work/releases.json" run >/dev/null; tr -d '\r' < "$work/out.txt"; }
list="[$(rel 0.9-alpha),$(rel 0.8-alpha),$(rel 0.12-alpha),$(rel 0.11-alpha),$(rel 0.10-alpha)]"
[ "$(pick "$list")" = "$dl/0.12-alpha/AllSet-0.12-alpha-forever.zip" ] \
  && pass "picks 0.12-alpha over 0.9-alpha" || fail "picks 0.12-alpha over 0.9-alpha (got $(pick "$list"))"
list="[$(rel 1.9),$(rel 1.0-beta),$(rel 0.99-alpha),$(rel 1.10),$(rel 1.2-beta)]"
[ "$(pick "$list")" = "$dl/1.10/AllSet-1.10-forever.zip" ] \
  && pass "picks 1.10 over 1.9 and 0.99-alpha" || fail "picks 1.10 (got $(pick "$list"))"
indented=$(printf '%s' "$list" | python3 -m json.tool 2>/dev/null || printf '%s' "$list")
[ "$(pick "$indented")" = "$dl/1.10/AllSet-1.10-forever.zip" ] \
  && pass "reads indented release lists" || fail "reads indented release lists"
[ -z "$(pick '[{"tag_name":"0.1","assets":[]}]')" ] && pass "no download in the list: picks nothing" || fail "no download in the list"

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
