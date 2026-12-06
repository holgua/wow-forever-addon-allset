# Getting AllSet test versions

Two ways to get AllSet test versions. Pick one.

## CurseForge app (the versions Holger puts on CurseForge)

1. Install AllSet in the CurseForge app with WoW Forever selected.
2. Right-click AllSet → **Release Type** → **Alpha**.

Not every test version goes to CurseForge: Holger picks which ones do. They show up here once CurseForge has reviewed them, which can take from minutes to a day.

## Every test version: a script (Windows, macOS, Linux)

[scripts/install](../scripts/install) has one script per system. Each installs the newest version (test versions included) in place of the old one; run it again for each new version.

- **Windows:** download [install-allset-windows.cmd](https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-windows.cmd) and double-click it. If Windows says it protected your PC, click **More info** → **Run anyway**.
- **macOS:** download [install-allset-macos.sh](https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-macos.sh), then in Terminal: `bash ~/Downloads/install-allset-macos.sh`
- **Linux** (Linux Mint, Ubuntu and others): right-click [install-allset-linux.sh](https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-linux.sh) and choose **Save Link As**, then in a terminal: `bash ~/Downloads/install-allset-linux.sh`

If WoW isn't in the usual place, see [scripts/install/README.md](../scripts/install/README.md).
