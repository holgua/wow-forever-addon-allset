# Getting AllSet test versions

Two ways to get AllSet test versions. Pick one.

## CurseForge app (the versions Holger puts on CurseForge)

1. Install AllSet in the CurseForge app with WoW Forever selected.
2. Right-click AllSet → **Release Type** → **Alpha**.

Not every test version goes to CurseForge: Holger picks which ones do. They show up here once CurseForge has reviewed them, which can take from minutes to a day.

## Every test version: a script (Windows, macOS, Linux)

[scripts/install](../scripts/install) has one script per system. Run it once: it installs the newest version (test versions included) and from then on keeps AllSet up to date by itself, when you sign in to your computer and a minute after you log out of WoW or type /reload. Nothing runs in between. A new version is there from your next /reload or login.

- **Windows:** download [install-allset-windows.cmd](https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-windows.cmd) and double-click it. If Windows says it protected your PC, click **More info** → **Run anyway**.
- **macOS:** download [install-allset-macos.sh](https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-macos.sh), then in Terminal: `bash ~/Downloads/install-allset-macos.sh` (no `chmod` needed). macOS then says a background item was added: that is the updater.
- **Linux** (Linux Mint, Ubuntu and others): right-click [install-allset-linux.sh](https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/scripts/install/install-allset-linux.sh) and choose **Save Link As**, then in a terminal: `bash ~/Downloads/install-allset-linux.sh`

Already using a script from before 8 Dec 2026? Run it once more as before: it updates itself and turns on the automatic updates.

To turn the automatic updates off: `bash ~/Downloads/install-allset-macos.sh off` (or `-linux.sh off`); on Windows, in a Command Prompt, `set ALLSET_AUTO=off` and then run the script from that window. `on` (`ALLSET_AUTO=on`) turns them on again.

If WoW isn't in the usual place, see [scripts/install/README.md](../scripts/install/README.md).
