# wsl

## wsl setup

These setup instructions are for wsl2.

* Install, or update, wsl (run from admin prompt, or using sudo)
  * `wsl --install` - install wsl (by hand: it needs an administrator prompt and a restart)
  * `wsl --update` - update wsl kernel and important components (`update.ps1` runs it on Windows)
* Check that you have a Linux distro installed, and if not install one (this guide is currently written for `Debian`)
  * `wsl -l -v` - list installed distros
  * `wsl -l -o` - list available distros
  * `wsl.exe --install -d <DistroName>` - install distro
* Set default distro
  * `wsl --status` - check operating status and default distro
  * `wsl --set-default <DistroName>` - set default Distro
* Copy [`wsl/.wslconfig`](./.wslconfig) to your Windows home directory (`%USERPROFILE%\.wslconfig`; sync does this on Windows), then run `wsl --shutdown` for it to take effect
  * `instanceIdleTimeout=-1` stops WSL shutting a distro down once its last `wsl.exe` terminal closes, so agents and sshd keep running for SSH clients such as the Herdr app. The distro then runs until `wsl --shutdown` or a reboot; remove the line to go back to WSL's default (15 seconds idle)
* Windows Terminal's Debian profile is the repo's own, in `windows-terminal/settings.json`: it runs `wsl.exe -d Debian --cd ~/projects`, so it works however the distro was installed, and `"disabledProfileSources": ["Windows.Terminal.Wsl"]` stops Terminal adding its own generated WSL and `docker-desktop` profiles
  * A distro installed with `wsl --install -d Debian` can also get a profile that WSL itself generates (`"source": "Microsoft.WSL"`), which `disabledProfileSources` doesn't cover *(seen on one machine; unverified whether its `guid` is the same everywhere)*. If it shows up, hide it with an entry under its `guid` with `"hidden": true`
* Open the Debian profile in Windows Terminal
* Follow [linux](../linux/README.md) setup steps to setup your distro
* Install [WSL UI](https://wsl-ui.octasoft.co.uk/downloads) (`install.ps1` does this on Windows)
  * `winget install --id OctasoftLtd.WSLUI`
  * Not the Microsoft Store copy, or one from its own installer: winget can't match those to this id, so `install.ps1` would add a second copy. Uninstall one of those first
  * Settings (leave at default if not mentioned)
    * Application
      * Terminal: Windows Terminal
      * Window behaviour: Always minimise to tray
    * Appearance
      * Color theme: Dracula

> N.B. See [wsl tips](#wsl-tips) for some general help with common operations.

## wsl tips

* Open file/folder in Windows VS Code from wsl prompt
  * `code <path>` - e.g. `code .` will open the current folder
* Move in and out of wsl from your Windows shell
  * `wsl` - move into wsl
  * `exit` - exit wsl
* If you need to restart wsl
  * `wsl --shutdown` - shutdown wsl
  * `wsl` - start wsl
* Move wsl distro
  * See [Moving WSL Distributions to Another Drive](https://wsl-ui.octasoft.co.uk/blog/moving-wsl-distributions-to-another-drive)
  * Or use WSL UI
