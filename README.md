# dotfiles

dotfiles and setup instructions and scripts for:

* [windows](./windows/README.md)
  * [wsl](./wsl/README.md)
* [linux](./linux/README.md)
* [dev proxy](./dev-proxy/README.md): names for dev servers on Windows and WSL, locally and from other devices
* [tailscale](./tailscale/README.md) (optional, personal): reach this machine, its WSL distro and its dev servers from your phone or other computers

## How the dotfiles are managed

* [`dotfiles.json`](./dotfiles.json) lists the files this repo manages and where each one goes. [`sync.ps1`](./sync.ps1) copies them into place as real files, merges changes from both sides and offers to copy local changes back into the repo (see [Syncing dotfiles](./linux/README.md#syncing-dotfiles)).
* [`install.ps1`](./install.ps1) sets up a machine and [`update.ps1`](./update.ps1) keeps its tools and dotfiles up to date, on Linux and on Windows. A bootstrap script installs PowerShell 7 first and then runs `install.ps1`: [`bootstrap.sh`](./bootstrap.sh) on Linux, [`bootstrap.ps1`](./bootstrap.ps1) on Windows (from Windows PowerShell). Both scripts run [`retire.ps1`](./retire.ps1)'s steps first, which remove tools the repo no longer installs.
