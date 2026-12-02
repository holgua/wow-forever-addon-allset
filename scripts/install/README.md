# Install scripts

Each script downloads the newest AllSet version from GitHub Releases (test versions included) and installs it into WoW Forever's `Interface/AddOns/AllSet`, replacing the old copy. Run it again for each new version. If the game is running, type `/reload` afterwards.

| System | Script | How to run |
| --- | --- | --- |
| Windows | [install-allset-windows.cmd](install-allset-windows.cmd) | Download, then double-click. If Windows says it protected your PC, click **More info** → **Run anyway**. |
| macOS | [install-allset-macos.sh](install-allset-macos.sh) | In Terminal: `bash ~/Downloads/install-allset-macos.sh` |
| Linux | [install-allset-linux.sh](install-allset-linux.sh) | In a terminal: `bash ~/Downloads/install-allset-linux.sh` |

Where they look for WoW:

- **Windows:** the folder Battle.net recorded, then `C:\Program Files (x86)\World of Warcraft` and `C:\Program Files\World of Warcraft`.
- **macOS:** `/Applications/World of Warcraft`.
- **Linux:** the usual Wine prefixes: Lutris (`~/Games/<name>/drive_c/…`), `~/.wine`, Steam/Proton `compatdata`, and Bottles.

If WoW is somewhere else, set `WOW_DIR` to the `World of Warcraft` folder (the one that contains `_forever_`):

- Windows (Command Prompt): `set WOW_DIR=D:\Games\World of Warcraft` and then run the script from that window.
- macOS and Linux: `WOW_DIR="/path/to/World of Warcraft" bash install-allset-macos.sh`

What they handle:

- **WoW not found** (or, on Linux, found in more than one Wine prefix): stops and says how to set `WOW_DIR`.
- **No `AddOns` folder yet:** creates it.
- **AllSet already installed:** says "already up to date" if it's the newest version, otherwise replaces it and says from which version to which. `ALLSET_FORCE=1` reinstalls anyway.
- **Folder not writable:** checks before downloading and says so; on Windows, right-click the script and choose **Run as administrator**.
- **No internet or a damaged download:** says so and changes nothing.
- **Failure halfway:** the new version is copied next to the old one and then swapped in, so the old version stays if anything goes wrong.
- **Where the script is saved and run from** doesn't matter.

`tests/` checks all of this on real Windows, macOS and Linux machines in the **Install scripts** workflow, on every change to these scripts and every new release.
