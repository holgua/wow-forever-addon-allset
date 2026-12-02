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

chmod -R u+w "$work"; rm -rf "$work"
echo "$failures failed"
[ $failures -eq 0 ]
