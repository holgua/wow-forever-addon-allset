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
curl -fsSL ${auth[@]+"${auth[@]}"} "https://api.github.com/repos/holgua/wow-forever-addon-allset/git/matching-refs/tags" > "$work/tags.json"
newest=$(grep -Eo '"refs/tags/[0-9]+\.[0-9]+(-[a-z]+)?"' "$work/tags.json" | tr -d '"' | sed 's|refs/tags/||' \
  | sort -t. -k1,1n -k2,2n | tail -1)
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

# An outdated copy of the script stops and links the new one; a current copy carries on.
printf '#!/bin/bash\nSCRIPT_VERSION=999\n' > "$work/newer.sh"
ALLSET_LATEST_SCRIPT_FILE="$work/newer.sh" ALLSET_FORCE=1 run; code=$?
[ $code -ne 0 ] && out_has "out of date" && out_has "raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-" \
  && [ -f "$addons/AllSet/AllSet.toc" ] && pass "outdated script: says so and links the new one" || fail "outdated script"
ALLSET_LATEST_SCRIPT_FILE="$scripts/install.sh" run; code=$?
[ $code -eq 0 ] && ! out_has "out of date" && pass "current script: carries on" || fail "current script"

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
