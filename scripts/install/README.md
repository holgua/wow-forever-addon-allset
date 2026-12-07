# Install scripts

Each script downloads the newest AllSet version from GitHub Releases (test versions included) and installs it into WoW Forever's `Interface/AddOns/AllSet`, replacing the old copy. Run it again for each new version. If the game is running, type `/reload` afterwards.

| System | Script | How to run |
| --- | --- | --- |
| Windows | [install-allset-windows.cmd](install-allset-windows.cmd) | Download, then double-click. If Windows says it protected your PC, click **More info** → **Run anyway**. |
| macOS | [install-allset-macos.sh](install-allset-macos.sh) | In Terminal: `bash ~/Downloads/install-allset-macos.sh` |
| Linux (Linux Mint, Ubuntu and others) | [install-allset-linux.sh](install-allset-linux.sh) | Right-click the link, **Save Link As**, then in a terminal: `bash ~/Downloads/install-allset-linux.sh` (`sh` works too). Needs curl or wget; Linux Mint and Ubuntu come with wget. |

Where they look for WoW:

- **Windows:** the folder Battle.net recorded, then on every local drive `Program Files (x86)\World of Warcraft`, `Program Files\World of Warcraft`, `World of Warcraft`, `Games\World of Warcraft`, `Battle.net\World of Warcraft` and `Blizzard\World of Warcraft`.
- **macOS:** `/Applications/World of Warcraft`, `~/Applications/World of Warcraft`, and on external drives `World of Warcraft`, `Applications/World of Warcraft` and `Games/World of Warcraft`.
- **Linux:** `Program Files (x86)\World of Warcraft` or `Program Files\World of Warcraft` in the usual Wine prefixes: `~/.wine`; Lutris (`~/Games/<name>`); Heroic (`~/Games/Heroic/Prefixes/<…>/<name>`); Steam/Proton `compatdata` in the Steam folder (`~/.local/share/Steam`, `~/.steam/steam`, `~/.steam/debian-installation`, Flatpak `~/.var/app/com.valvesoftware.Steam/…`) and in every Steam library on other drives (`libraryfolders.vdf`); Bottles (`~/.local/share/bottles` and Flatpak `~/.var/app/com.usebottles.bottles/…`); Faugus (`~/Faugus/<name>`); PlayOnLinux (`~/.PlayOnLinux/wineprefix/<name>`).

If WoW is somewhere else, set `WOW_DIR` to the `World of Warcraft` folder (the one that contains `_forever_`):

- Windows (Command Prompt): `set WOW_DIR=D:\Games\World of Warcraft` and then run the script from that window.
- macOS and Linux: `WOW_DIR="/path/to/World of Warcraft" bash install-allset-macos.sh`

What they handle:

- **WoW not found, or found in more than one place:** stops and says how to set `WOW_DIR`.
- **No `AddOns` folder yet:** creates it.
- **AllSet already installed:** says "already up to date" if it's the newest version or the same one under another label (198-alpha when 198-beta is out: a beta or stable version is a tested alpha under its own number), otherwise replaces it and says from which version to which. `ALLSET_FORCE=1` reinstalls anyway.
- **Folder not writable:** checks before downloading and says so; on Windows, right-click the script and choose **Run as administrator**.
- **Which version:** the highest version number among the repository's tags (127 before 126-beta, any single number before 0.124-alpha, 0.20-alpha before 0.9-alpha). Tags, not GitHub's release list, which once left out 0.20-alpha for more than 15 minutes after it was published. A version tagged a moment ago whose download isn't there yet is skipped for the one before it.
- **No internet, GitHub limiting requests, or a damaged download:** says which and changes nothing.
- **Failure halfway:** the new version is copied next to the old one and then swapped in, so the old version stays if anything goes wrong, including when the script is stopped mid-swap.
- **Where the script is saved and run from** doesn't matter.
- **An old copy of the script:** each script carries a version (`SCRIPT_VERSION`, `$scriptVersion` on Windows) and compares it with the copy on `main` first. If its own is lower, it replaces itself with the copy from `main` and runs that, once (Holger, 5 Dec 2026: testers shouldn't have to download it again). It does so only for a whole copy of the script: on macOS and Linux the `#!/bin/bash` line, its own address and no syntax error (`bash -n`); on Windows its own address and the batch part up to `#>` unchanged byte for byte, because `cmd.exe` goes on reading the file after PowerShell returns. Where it can't (a folder it may not write to, a broken download), it stops, changes nothing, links the new one and says how to save it. Raise the number with every change to how a script works. Copies from before 5 Dec 2026 can't replace themselves yet: those testers download the script once more.

`tests/` checks all of this in the **Install scripts** workflow. Linux first (Holger, 7 Dec 2026): after every new release and on every change to these scripts, Linux machines run all three scripts' tests, the macOS script with bash and the Windows script's PowerShell part with `pwsh` (about a minute). Real macOS and Windows machines run only on a change to these scripts or the workflow, and by hand before every beta or stable version: only they check the macOS folders and tools, macOS's bash 3.2, `cmd.exe` starting the Windows script, `icacls` and drive letters (`test-windows.ps1` says SKIP for those on Linux).

## Security

The scripts run on testers' computers, so they trust as little as possible:

- **Only this repository.** The download address must be `https://github.com/holgua/wow-forever-addon-allset/releases/download/…/AllSet-…-forever.zip`; anything else is refused. Only `https` is used, with TLS 1.2 or newer, including redirects (with wget, which can't refuse a redirect in advance, an answer that went through a non-https address is thrown away).
- **Look before unpacking.** Every path in the zip must be inside `AllSet/`, with no `..` and no links. After unpacking, the folder may only hold plain add-on files (`.lua`, `.toc`, `.xml`, `.tga`, `.blp`, `.ttf`, `.ogg`, `.mp3`, `.txt`, `.md`, `LICENSE`): no hidden files, no programs. Downloads over 20 MB are refused.
- **Nothing runs.** The scripts only copy files into `Interface/AddOns/AllSet`. They never run anything they download, and the game runs add-on code in its own sandbox, without access to the rest of the computer.
- **No elevated rights needed,** and none are suggested except on Windows when the WoW folder itself requires it.
- **No secrets.** A `GITHUB_TOKEN` in a tester's environment is never sent anywhere; only GitHub's own test machines use one, and only towards `api.github.com`.

What the scripts can't protect against, and how it's covered instead:

- **A fake copy of a script.** Testers should only get the scripts from this repository (links in [docs/TESTERS.md](../../docs/TESTERS.md)), never from a chat attachment or another site.
- **Someone publishing a bad release from this repository.** That needs write access to the repository; see "Repository protection" in [docs/RELEASING.md](../../docs/RELEASING.md).
