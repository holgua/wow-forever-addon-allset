# Install scripts

Each script downloads the newest AllSet version from GitHub Releases (test versions included) and installs it into WoW Forever's `Interface/AddOns/AllSet`, replacing the old copy, together with AllSet-Tests, the self test's add-on for testers (`/allset-tests`), from the same version into `Interface/AddOns/AllSet-Tests` (since `SCRIPT_VERSION` 8, 8 Dec 2026), and turns on automatic updates (below), so a tester runs it once. If the game is running, type `/reload` afterwards.

## Automatic updates (Holger, 8 Dec 2026)

A run by hand leaves a copy of the script in the user's own folders and has it run by itself a minute after the game saves its settings (it writes `WTF/Account/<account>/SavedVariables` at /reload, logout and quit); the next /reload or login loads what it installed, one version behind at most (Holger, 8 Dec 2026: "make it so that /reload is the thing that triggers an update. no worries, if we lag one version behind"; it also ran at sign-in until then). No timer: nothing runs in between (Holger: "i dont want the script to run needlessly every 30mins"; the options compared: project files, `auto-update/auto-update-triggers.png`). Each run is one request for the tag list and downloads only when there is a newer version; it waits a minute first (the game may still be saving or loading a /reload) and tries twice more, a minute apart, when GitHub can't be reached (exit code 3).

| System | The copy | What starts it | Its output |
| --- | --- | --- | --- |
| Linux | `~/.local/share/AllSet/install-allset-linux.sh` | systemd user units in `~/.config/systemd/user`: `allset-update.path`, enabled, starts `allset-update.service`, which isn't enabled by itself (`PathChanged=` on `WTF`, `WTF/Account` and each `WTF/Account/*/SavedVariables`) | `journalctl --user -u allset-update` |
| macOS | `~/Library/Application Support/AllSet/install-allset-macos.sh` | a launchd agent, `~/Library/LaunchAgents/com.github.holgua.allset-update.plist` (`WatchPaths` on the same folders, no `RunAtLoad`) | `~/Library/Logs/AllSet-update.log` |
| Windows | `%LOCALAPPDATA%\AllSet\install-allset-windows.cmd` | `watch.ps1` next to it, started at sign-in by the user's Run key (`HKCU\...\Run`, "AllSet update", no admin rights) through `conhost.exe --headless`; Task Scheduler can't start a task on a file change, so it sleeps in `FileSystemWatcher` on `WTF` and its subfolders and updates nothing at sign-in | `%LOCALAPPDATA%\AllSet\update.log` |

- **Off and on:** `bash install-allset-macos.sh off` (Linux the same); on Windows `set ALLSET_AUTO=off`, then the script from that window (its batch part can't take arguments without breaking older copies' self-update). Off removes the copy, the units, agent or Run entry and the watcher, and leaves a file `automatic-updates-off` there so a later run by hand doesn't turn them on again; `on` (`ALLSET_AUTO=on`) does.
- **Where it can't:** Linux without a systemd user session, or a folder it may not write to: the install works and the script says to run it for each version.
- **WoW moved, or a new WoW account:** run the script by hand once more; the folders to watch and `WOW_DIR` are written when it runs by hand. A run the units, agent or watcher start leaves them as they are.
- **Copies from before the sign-in run was dropped** (Holger: "will you clean that up?"): their next run replaces them with the copy from `main`, which takes the sign-in run out (the service's `[Install]` section and its enabling, the agent's `RunAtLoad`, the watcher's first update), so testers do nothing.
- The copy updates itself from `main` like any copy (raise `SCRIPT_VERSION`), so a fix to the scripts reaches every tester with their next update.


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
- **Both add-ons, every run:** AllSet and AllSet-Tests of one version, two zips of one release (`AllSet-<version>-forever.zip`, `AllSet-Tests-<version>-forever.zip`). AllSet-Tests is installed when it is missing even if AllSet is up to date. Both or neither: a version whose second zip isn't up yet is skipped for the one before it, and when no newer version has both, the installed one stays ("AllSet 240-alpha stays: no newer version has both of its downloads on GitHub yet. Nothing was changed."). AllSet's zip holds a second folder since 23 Dec 2026, `AllSet_Bosses` (the bosses' texts, which the game loads on demand); it is installed with AllSet and taken away with it when a version has none. All folders are staged next to their old copies and swapped together; a failed swap puts every old copy back.
- **AllSet already installed:** says "already up to date" if it's the newest version (and AllSet-Tests is that version too) or the same one under another label (198-alpha when 198 is out: a stable version is a tested alpha under its own number), otherwise replaces it and says from which version to which. `ALLSET_FORCE=1` reinstalls anyway.
- **Folder not writable:** checks before downloading and says so; on Windows, right-click the script and choose **Run as administrator**.
- **Which version:** the highest version number among the repository's tags (127 before 126-beta, any single number before 0.124-alpha, 0.20-alpha before 0.9-alpha). Tags, not GitHub's release list, which once left out 0.20-alpha for more than 15 minutes after it was published. A version tagged a moment ago whose download isn't there yet is skipped for the one before it.
- **No internet, GitHub limiting requests, or a damaged download:** says which and changes nothing.
- **Failure halfway:** the new version is copied next to the old one and then swapped in, so the old version stays if anything goes wrong, including when the script is stopped mid-swap.
- **Where the script is saved and run from** doesn't matter.
- **An old copy of the script:** each script carries a version (`SCRIPT_VERSION`, `$scriptVersion` on Windows) and compares it with the copy on `main` first. If its own is lower, it replaces itself with the copy from `main` and runs that, once (Holger, 5 Dec 2026: testers shouldn't have to download it again). It does so only for a whole copy of the script: on macOS and Linux the `#!/bin/bash` line, its own address and no syntax error (`bash -n`); on Windows its own address and the batch part up to `#>` unchanged byte for byte, because `cmd.exe` goes on reading the file after PowerShell returns. Where it can't (a folder it may not write to, a broken download), it stops, changes nothing, links the new one and says how to save it. Raise the number with every change to how a script works. Copies from before 5 Dec 2026 can't replace themselves yet: those testers download the script once more.

`tests/` checks all of this in the **Install scripts** workflow. Until the first release with AllSet-Tests' zip, the tests install a zip built from the checkout under the newest version's number (`scripts/tests_zip.py`), through `ALLSET_DOWNLOAD_DIR`, a test-only folder laid out as the releases. Linux first (Holger, 7 Dec 2026): after every new release and on every change to these scripts, Linux machines run all three scripts' tests, the macOS script with bash and the Windows script's PowerShell part with `pwsh` (about a minute). Real macOS and Windows machines run only on a change to these scripts or the workflow, and by hand before every beta or stable version: only they check the macOS folders and tools, macOS's bash 3.2, `cmd.exe` starting the Windows script, `icacls` and drive letters (`test-windows.ps1` says SKIP for those on Linux).

## Security

The scripts run on testers' computers, so they trust as little as possible:

- **Only this repository.** The download address must be `https://github.com/holgua/wow-forever-addon-allset/releases/download/…/AllSet-…-forever.zip` or `…/AllSet-Tests-…-forever.zip`; anything else is refused. Only `https` is used, with TLS 1.2 or newer, including redirects (with wget, which can't refuse a redirect in advance, an answer that went through a non-https address is thrown away).
- **Look before unpacking.** Every path in the zip must be inside its own add-on's folder (`AllSet/`, with `AllSet_Bosses/` beside it, or `AllSet-Tests/`), with no `..` and no links. After unpacking, each folder must have its `.toc` and may only hold plain add-on files (`.lua`, `.toc`, `.xml`, `.tga`, `.blp`, `.ttf`, `.ogg`, `.mp3`, `.txt`, `.md`, `LICENSE`): no hidden files, no programs. Downloads over 20 MB are refused.
- **Runs by itself, as the user.** The automatic updates run the same script with the user's own rights, from the user's own folders, and change nothing outside them and AllSet's add-on folders; they pull code only from `main` and zips only from this repository's releases, as a run by hand does.
- **Nothing runs.** The scripts only copy files into `Interface/AddOns/AllSet`, `Interface/AddOns/AllSet_Bosses` and `Interface/AddOns/AllSet-Tests`. They never run anything they download, and the game runs add-on code in its own sandbox, without access to the rest of the computer.
- **No elevated rights needed,** and none are suggested except on Windows when the WoW folder itself requires it.
- **No secrets.** A `GITHUB_TOKEN` in a tester's environment is never sent anywhere; only GitHub's own test machines use one, and only towards `api.github.com`.

What the scripts can't protect against, and how it's covered instead:

- **A fake copy of a script.** Testers should only get the scripts from this repository (links in [docs/TESTERS.md](../../docs/TESTERS.md)), never from a chat attachment or another site.
- **Someone publishing a bad release from this repository.** That needs write access to the repository; see "Repository protection" in [docs/RELEASING.md](../../docs/RELEASING.md).
