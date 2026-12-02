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
