# Getting AllSet test versions

Two ways to get every new AllSet test version automatically. Pick one.

## Fastest: WowUp (minutes after a change)

New versions reach WowUp a few minutes after they are built. Nobody has to approve them.

1. Install [WowUp](https://wowup.io) (version 2.24.1 or later knows WoW Forever).
2. Start WowUp and pick your **WoW Forever** installation at the top.
3. Go to **Get Addons** → **Install from URL**, paste `https://github.com/holgua/wow-forever-addon-allset` and click **Import**, then **Install**.
4. From then on, AllSet updates like any other add-on in WowUp: **My Addons** → **Update All**, with the game closed.

If you already have AllSet from the CurseForge app, remove it there first, so only one app updates it.

## CurseForge app (after CurseForge has reviewed the version)

1. Install AllSet in the CurseForge app with WoW Forever selected.
2. Right-click AllSet → **Release Type** → **Alpha**.

Test versions show up here once CurseForge has reviewed them, which can take from minutes to a day.

## By hand with a script (Windows, macOS, Linux)

[scripts/install](../scripts/install) has one script per system. Each installs the newest version (test versions included) in place of the old one; run it again for each new version.

- **Windows:** download [install-allset-windows.cmd](https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-windows.cmd) and double-click it. If Windows says it protected your PC, click **More info** → **Run anyway**.
- **macOS:** download [install-allset-macos.sh](https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-macos.sh), then in Terminal: `bash ~/Downloads/install-allset-macos.sh`
- **Linux** (Linux Mint, Ubuntu and others): right-click [install-allset-linux.sh](https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-linux.sh) and choose **Save Link As**, then in a terminal: `bash ~/Downloads/install-allset-linux.sh`

If WoW isn't in the usual place, see [scripts/install/README.md](../scripts/install/README.md).
