# windows

## Automated setup

On a fresh Windows 11 machine, in an ordinary terminal (not as administrator):

1. Install Git for Windows: `winget install --id Git.Git --custom '/COMPONENTS="gitlfs,assoc,assoc_sh"'` (see [git and the dotfiles repo](#git-and-the-dotfiles-repo) for the components)
2. In a new terminal, clone the repo: `git clone https://github.com/<user>/dotfiles.git $env:USERPROFILE\.dotfiles`
3. `cd $env:USERPROFILE\.dotfiles`, then `powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1`
   * `-WhatIf` previews instead; it still installs PowerShell 7, which the preview runs in
   * Sign out and in afterwards, so the new `PATH`, `PROJECTS_DIR` and profile apply (a new Windows Terminal window can still have the old environment)

[`bootstrap.ps1`](../bootstrap.ps1) installs PowerShell 7 with winget if it's missing and runs [`install.ps1`](../install.ps1), which:

* Installs the Windows packages with [winget](https://learn.microsoft.com/en-us/windows/package-manager/winget/) (the list is in [`lib/WindowsPackages.psm1`](../lib/WindowsPackages.psm1)), the .NET SDK of each major version in active support, the newest Ruby, uv's Python, the VS Code extensions in [`vscode/extensions.txt`](../vscode/extensions.txt), Claude Code, herdr and the Herdr app, and makes the system Node fnm's default
* Applies the dotfiles with [`sync.ps1`](../sync.ps1) (see [Syncing dotfiles](../linux/README.md#syncing-dotfiles); on Windows, a live file whose only difference is CRLF line endings counts as the same)
* Runs the setup actions: Windows PowerShell's execution policy, Explorer showing hidden files and extensions, the projects folder (`PROJECTS_DIR`), long paths and Developer Mode (one administrator prompt, for whichever are still off), the SSH key for WSL, and herdr's Claude Code integration

Installers that need administrator rights ask through UAC themselves, so a fresh install shows several prompts; declining one leaves that package or setting out and says so. `install.ps1` and `update.ps1` are safe to run again: what's already done is skipped.

`pwsh ./update.ps1` (`-WhatIf` to preview) upgrades the listed winget packages (only those, not `winget upgrade --all`), installs a newly supported .NET SDK or Ruby line, updates uv's Python, WSL, Claude Code and herdr, pulls and syncs the dotfiles and runs the setup actions. `pwsh ./sync.ps1` on its own works as on Linux.

### What stays manual

* WSL and its distro (see [wsl](../wsl/README.md)), and the WSL side of the Herdr app: the `Host <distro>-wsl` entry in `%USERPROFILE%\.ssh\config`, and adding `id_ed25519_wsl.pub` to WSL's `~/.ssh/authorized_keys` (see [herdr app](#herdr-app))
* The personal (taste) settings, Clipboard history and the Windows Search exclusion (see [windows settings](#windows-settings))
* VS Code: Workspace Trust, and Settings Sync: if it's on (Accounts menu), turn off *Settings*, *Keyboard Shortcuts* and *Extensions* in *Settings Sync: Configure…*, as the repo manages all three
* Per-machine values, none of them in the repo:
  * `~/.gitconfig.local` for git settings that differ on this machine, e.g. `[user]` `email = <work address>`; `git/.gitconfig` includes it last, so its values win, and git ignores it when it's missing
  * `~/.secrets.ps1` for private environment variables in PowerShell, as lines such as `$env:<NAME> = '...'`; the profile dot-sources it when it exists
  * Windows environment variables for programs started outside a shell (Settings → System → About → Advanced system settings → Environment Variables)
  * `PROJECTS_DIR` on a machine whose projects are elsewhere, e.g. `D:\Projects`: set it as a user variable before `install.ps1`, which otherwise sets it to `%USERPROFILE%\Projects`. Windows Terminal starts new tabs there. Terminal sees a newly set variable only once every `WindowsTerminal.exe` has ended: closing its windows can leave one running, and signing out and in ends it
* Signing in to apps and their own settings: Claude Code (`claude`), GitKraken ([gitkraken](../gitkraken/README.md)), Docker Desktop, PowerToys, 1Password and Chrome; making Windows Terminal the default terminal; pinning apps to the taskbar
* In the Herdr app: switching to the `my-main` layout and adding the WSL machine (see [herdr app](#herdr-app))
* Optional: [Tailscale](#tailscale-optional-personal), [NextDNS](#other-tools), the [dev proxy](#dev-proxy) and [pgAdmin](#other-tools)

### Moving an existing Windows machine over

For a machine set up before the scripts, which already has its own copies of the dotfiles (and maybe Chocolatey):

1. Pull the repo (`git pull` in `%USERPROFILE%\.dotfiles`)
2. `pwsh ./sync.ps1 -NoPull`, in a terminal, without `-InitialApply`: each live file that differs from the repo opens in VS Code's merge editor, so this machine's own extras can be kept. This also creates sync's state folder, so `install.ps1` doesn't back up and replace the files instead
3. Check `pwsh ./install.ps1 -WhatIf`'s list of packages to install. A program installed outside winget that winget can't match to the list's id shows as one to install although it's there, and `install.ps1` would install a second copy: uninstall it first (e.g. a Chrome or WSL UI installed from their own sites)
4. `pwsh ./install.ps1`, then sign out and in, so Windows Terminal picks up `PROJECTS_DIR`
5. If Chocolatey is installed, from an **administrator** Windows PowerShell: `powershell -ExecutionPolicy Bypass -File .\windows\remove-chocolatey.ps1` previews what happens to each Chocolatey package (a package not in its plan is reported and left alone); then run it again with `-Apply`. It keeps Chocolatey's Python 3.15 until uv's Python is installed (`-ForcePython315` overrides), and plain JetBrains Mono until `-ForceJetBrainsMono` says GitKraken uses the Nerd Font
6. If PowerShell 7 is the MSI (`(Get-Command pwsh).Source` is under `Program Files\PowerShell\7`), replace it with the MSIX, from an **administrator** Windows PowerShell with every PowerShell 7 window closed: `winget uninstall --id Microsoft.PowerShell --exact --source winget`, then `winget install --id Microsoft.PowerShell --exact --source winget`. Open a new terminal afterwards
7. `pwsh ./update.ps1`: upgrades the programs adopted from Chocolatey with winget, and removes Aspire's script install now that winget's Aspire is there

## Manual setup (reference)

The steps the scripts automate, one by one, in the order to follow by hand on a fresh machine: for a machine without the scripts, or to check or redo one step. The steps under [What stays manual](#what-stays-manual) are here too.

Install with winget (it comes with Windows 11 as App Installer) wherever a winget package exists, rather than the Microsoft Store or Chocolatey; the rest use their own installers. Don't install one tool from both.

Run the `winget install` commands in an ordinary terminal; an installer that installs for all users asks for elevation itself. Open a new terminal after an install before using the command it added, so the new `PATH` applies.

### windows settings

* Turn on long paths (administrator PowerShell). Git handles long paths itself with `core.longpaths` from `git/.gitconfig`; this setting lets other tools, such as Node and Python, use them too ([Maximum path length limitation](https://learn.microsoft.com/en-us/windows/win32/fileio/maximum-file-path-limitation))
  * `New-ItemProperty -Path HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem -Name LongPathsEnabled -Value 1 -PropertyType DWORD -Force`
* Turn on Developer Mode (administrator PowerShell; on every machine), which among other things lets a non-administrator create symlinks
  * `New-ItemProperty -Path HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock -Name AllowDevelopmentWithoutDevLicense -Value 1 -PropertyType DWORD -Force` (create the key first if it's missing), or Settings → System → For developers → Developer Mode
* Let Windows PowerShell run local scripts, so it loads the profile below (its default on Windows 11 is `Restricted`; PowerShell 7's is already `RemoteSigned`)
  * In Windows PowerShell: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`
* Set the projects folder, where new terminal tabs start (`windows-terminal/settings.json` starts them in `%PROJECTS_DIR%`), and create it
  * `[Environment]::SetEnvironmentVariable('PROJECTS_DIR', "$env:USERPROFILE\Projects", 'User')` (or another folder on a machine that keeps projects elsewhere, e.g. `D:\Projects`)
  * `New-Item -ItemType Directory $env:USERPROFILE\Projects`
* Settings for development
  * File Explorer → Options → View: *Show hidden files, folders and drives* on, *Hide extensions for known file types* off
  * Settings → System → Clipboard → Clipboard history: On
  * Settings → Privacy & security → Searching Windows → Add an excluded folder: the projects folder (`%PROJECTS_DIR%`), so indexing leaves project folders (and their `node_modules`) alone
* Personal settings (taste, not needed for development)
  * Settings → Apps → Installed apps: uninstall anything not wanted; Microsoft Store → Downloads: update all apps
  * File Explorer → Options → General: *Open File Explorer to* This PC; *Privacy* options all off. Quick access: unpin Music and Videos, pin the user folder and the projects folder
  * Settings → Personalisation → Colours: Mode Dark, accent colour Automatic, *Show accent colour on Start and taskbar* and *on title bars and window borders* on
  * Settings → Personalisation → Start: *Show most used apps* on, *Show recently opened items* and *Show recommendations* off; Folders: Settings on
  * Settings → Personalisation → Taskbar: Search hidden, Widgets off, taskbar alignment Left; *Other system tray icons*: PowerToys Awake on; unpin apps not wanted
  * Settings → Apps → Advanced app settings → *Archive apps*: Off; Settings → Apps → Startup: Microsoft Edge off
  * Settings → Gaming → Game Mode: Off
  * Settings → Accounts → OneDrive (or OneDrive's own settings) → Backup: Pictures

### git and the dotfiles repo

* Install [Git for Windows](https://git-scm.com/downloads/win) (Claude Code's Bash tool and the status line use its Git Bash), without its File Explorer menu entries (*Open Git Bash here*, *Open Git GUI here*) or its Git Bash profile in Windows Terminal
  * `winget install --id Git.Git --custom '/COMPONENTS="gitlfs,assoc,assoc_sh"'`
  * `/COMPONENTS=` selects only the components it names ([Inno Setup command line](https://jrsoftware.org/ishelp/topic_setupcmdline.htm)), so this keeps Git LFS and the `.git*`/`.sh` file associations and leaves out the `ext` (File Explorer integration) and `windowsterminal` components ([Git's silent install options](https://gitforwindows.org/silent-or-unattended-installation)) *(unverified: that winget's `--custom` passes it through as intended, and that a later upgrade keeps the selection)*
* Clone this repo to `%USERPROFILE%\.dotfiles` (Windows has its own clone, separate from WSL's); the steps below copy files from it
  * `git clone https://github.com/<user>/dotfiles.git $env:USERPROFILE\.dotfiles`
* Copy git config
  * `git/.gitconfig` -> `%USERPROFILE%\.gitconfig`
  * It ends by including `~/.gitconfig.local`, for settings that differ on this machine (see [What stays manual](#what-stays-manual))
  * Git for Windows also has a system config (`C:\Program Files\Git\etc\gitconfig`) with the installer's choices, which may include `core.autocrlf=true`, `pull.rebase=false` and `init.defaultBranch=master` *(seen on a Chocolatey install; a winget install may differ)*, and `credential.helper=manager` ([Git Credential Manager](https://github.com/git-ecosystem/git-credential-manager)). `.gitconfig` overrides the first three, and the repo's `.gitattributes` checks its own files out with LF even before `.gitconfig` is applied; the credential helper comes only from the system config. Check with `git config --show-origin --get pull.rebase` (it should print `true` from `.gitconfig`)

### vscode

* Install [VS Code](https://code.visualstudio.com/) (the default is a per-user install; `.gitconfig` uses `code` as git's editor)
  * `winget install --id Microsoft.VisualStudioCode`
* Copy VS Code settings and keybindings
  * `vscode/settings.json` -> `%APPDATA%\Code\User\settings.json`
  * `vscode/keybindings.json` -> `%APPDATA%\Code\User\keybindings.json` (`Alt+Shift+F` runs stylelint's autofix in CSS, SCSS and Less files)
* Manage Workspace Trust: add the projects folder (`%PROJECTS_DIR%`) as a trusted folder
* If [Settings Sync](https://code.visualstudio.com/docs/configure/settings-sync) is on (Accounts menu), turn off *Settings*, *Keyboard Shortcuts* and *Extensions* in *Settings Sync: Configure…*: the repo manages all three
* Pin VS Code to the taskbar
* Install the extensions in [`vscode/extensions.txt`](../vscode/extensions.txt) (one id per line; `ms-vscode-remote.remote-wsl` is the one WSL needs)
  * `Get-Content $env:USERPROFILE\.dotfiles\vscode\extensions.txt | ForEach-Object { code --install-extension $_ }` (in a new terminal, so `code` is on `PATH`)

### powershell and windows terminal

* Install [PowerShell 7](https://learn.microsoft.com/en-us/powershell/scripting/install/install-powershell-on-windows)
  * `winget install --id Microsoft.PowerShell --source winget`
  * This installs the MSIX package, for your user only, run through the `pwsh` app execution alias in `%LOCALAPPDATA%\Microsoft\WindowsApps`. From PowerShell 7.7.0 there is no MSI, so the MSIX is the one winget can keep up to date; it can't set a `LocalMachine` execution policy or all-users profiles, which these dotfiles don't use ([Install PowerShell on Windows](https://learn.microsoft.com/en-us/powershell/scripting/install/install-powershell-on-windows))
  * A machine with the older MSI (in `Program Files\PowerShell\7`) can't be upgraded past 7.6 by winget, which refuses to change installer type (`0x8A15008E`) and finds no MSI for 7.7: replace it as in [Moving an existing Windows machine over](#moving-an-existing-windows-machine-over)
* Windows Terminal comes with Windows 11; to install or update it
  * `winget install --id Microsoft.WindowsTerminal`
* Install the JetBrainsMono Nerd Font (the Terminal, VS Code, GitKraken, the Herdr app and the prompt all use it; plain JetBrains Mono has no winget package and isn't needed)
  * Its family name is `JetBrainsMono Nerd Font`, but font pickers that list the older (GDI) name show it as `JetBrainsMono NF`, as the Terminal's and the Herdr app's settings do; either name works
  * Keep only one Nerd Fonts version installed: older v2 or per-user copies registered under the same family name mix with it and show the wrong icons
  * `winget install --id DEVCOM.JetBrainsMonoNerdFont`
* Copy Windows Terminal config (Terminal applies it straight away, so it can stay open)
  * `windows-terminal/settings.json` -> `%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json`
  * The repo keeps the file in Terminal's own format (4-space indents), as Terminal rewrites it that way
  * Its Debian profile is the repo's own (`wsl.exe -d Debian --cd ~/projects`), and `disabledProfileSources` stops Terminal adding its generated WSL and `docker-desktop` profiles (see [wsl](../wsl/README.md))
* Make Windows Terminal the default terminal
  * In Windows Terminal: Settings → Startup → Default terminal application: Windows Terminal
* Pin Windows Terminal to the taskbar
* Install [Starship](https://starship.rs/)
  * `winget install --id Starship.Starship`
* Copy Starship config
  * `starship/starship.toml` -> `%USERPROFILE%\.config\starship.toml`

### node, python and other runtimes

* Install Node.js LTS as the system Node
  * `winget install --id OpenJS.NodeJS.LTS`
* Install [fnm](https://github.com/Schniz/fnm) for projects that need another Node version (the profile below runs `fnm env --use-on-cd`, so a project's `.node-version` or `.nvmrc` switches to it)
  * `winget install --id Schniz.fnm`
  * `fnm default system` - make the winget Node the default in new shells, so fnm only steps in for projects that ask for another version (fnm's docs don't mention it; `fnm list` then shows `* system default`, and a new shell should get the winget Node: check with `node --version`)
* Install [pnpm](https://pnpm.io/)
  * `winget install --id pnpm.pnpm`
  * A project that pins pnpm in `package.json`'s `packageManager` field gets that version: pnpm switches to it itself (its `pmOnFail` setting decides how). Corepack isn't needed (Node 25 and later don't include it; `npm install -g corepack` adds it for a project that does need it)
* Install Python, the latest 3.x (Claude Code uses `python`; see [Claude Code → Windows](../claude/README.md#windows))
  * Install [uv](https://docs.astral.sh/uv/), which installs and updates Python the same way on Windows and Linux: `winget install --id astral-sh.uv`
  * In a new terminal: `uv python install --default --preview-features python-install-default` - the latest Python; uv puts its Python executables in `%USERPROFILE%\.local\bin`, and `--default` (which uv calls experimental, hence `--preview-features python-install-default` to turn its warning off) adds plain `python` and `python3` ones *(uv's docs don't say whether that includes `python.exe` on Windows: check `python --version` afterwards)*; `uv python upgrade` updates it to the latest patch later
  * Turn off the Store's `python.exe` and `python3.exe` aliases (Settings → Apps → Advanced app settings → App execution aliases, the two "App Installer" entries): they sit in `%LOCALAPPDATA%\Microsoft\WindowsApps`, which comes before `%USERPROFILE%\.local\bin` on the user `PATH`, so while they're on, `python` only offers the Microsoft Store. `install.ps1` warns when they're on
  * The per-version installers (`Python.Python.3.<minor>`) aren't made for Python 3.16 or later ([Using Python on Windows](https://docs.python.org/3/using/windows.html)), so they're not used
* Install the .NET SDK of each major version in active support ([.NET support policy](https://dotnet.microsoft.com/en-us/platform/support/policy/dotnet-core); the scripts read the list from .NET's [`releases-index.json`](https://dotnetcli.blob.core.windows.net/dotnet/release-metadata/releases-index.json): .NET 10 and 11 on 2026-11-29); install an older SDK only when a project needs it
  * `winget install --id Microsoft.DotNet.SDK.<major>`, e.g. `Microsoft.DotNet.SDK.10`
* Install the [Aspire CLI](https://aspire.dev/get-started/install-cli/) (the `aspire` plugin's skills use it but never install it)
  * `winget install --id Microsoft.Aspire`
* Install Ruby, the latest version
  * `winget install --id RubyInstallerTeam.Ruby.4.0` (`winget search --id RubyInstallerTeam` lists the versions; the `RubyWithDevKit` packages add MSYS2 for gems that build native extensions)
* Install [jq](https://jqlang.org/) (coding agents use it to read JSON, and the Claude Code status line needs it: see [Status line](../claude/README.md#status-line))
  * `winget install --id jqlang.jq`

### powershell profile

* Copy the PowerShell profile to both PowerShell 7 and Windows PowerShell (it starts Starship and fnm, installed above)
  * `powershell/Microsoft.PowerShell_profile.ps1` -> the path `$PROFILE` prints in each: `Documents\PowerShell\Microsoft.PowerShell_profile.ps1` for PowerShell 7 and `Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1` for Windows PowerShell
  * When OneDrive backs up Documents, the folder is under OneDrive (e.g. `%USERPROFILE%\OneDrive\Documents`), so use the path `$PROFILE` prints rather than typing it
  * On its first run the profile installs the [Terminal-Icons](https://github.com/devblackops/Terminal-Icons) module, which asks to trust the PowerShell Gallery (and, in Windows PowerShell, to install the NuGet provider)
  * It dot-sources `~/.secrets.ps1` when it exists, for private environment variables (see [What stays manual](#what-stays-manual))

### wsl

* See [wsl](../wsl/README.md). Docker Desktop, the herdr app, the dev proxy and Tailscale below all expect WSL and its distro to be set up.

### other tools

* Install the Azure tools
  * `winget install --id Microsoft.AzureCLI`
  * `winget install --id Microsoft.Azd` - Azure Developer CLI
* Install [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) (it uses WSL 2 and adds its own `docker-desktop` distro)
  * `winget install --id Docker.DockerDesktop`
  * Use WSL 2 when the installer asks, and sign in with GitHub
  * Settings → General: *Start Docker Desktop when you sign in to your computer* on, *Open Docker Dashboard when Docker Desktop starts* off
  * Extensions: add Disk Usage and Logs Explorer
* Install [1Password](https://1password.com/downloads/windows)
  * `winget install --id AgileBits.1Password`
* Install [NextDNS](https://nextdns.io/) (optional; some dev proxy and Tailscale steps exist only because of a DNS filter: see [DNS filters](../dev-proxy/README.md#optional-dns-filters))
  * `winget install --id NextDNS.NextDNS`
* Install [7-Zip](https://www.7-zip.org/)
  * `winget install --id 7zip.7zip`
* Install [Beyond Compare](https://www.scootersoftware.com/)
  * `winget install --id ScooterSoftware.BeyondCompare.5`
* Install [PowerToys](https://learn.microsoft.com/en-us/windows/powertoys/)
  * `winget install --id Microsoft.PowerToys`
  * Paste As Plain Text: activation shortcut `Ctrl+Shift+V`
  * PowerToys Run: off (Command Palette is used instead); if it's turned on, *Generate thumbnails from files* off and the Windows Terminal plugin on
  * Command Palette: activation shortcut `Alt+Space`, *Backspace goes back* on, *Single-click activation* on
* Install [pgAdmin](https://www.pgadmin.org/)
  * `winget install --id PostgreSQL.pgAdmin`
* Install [Azure Storage Explorer](https://azure.microsoft.com/en-us/products/storage/storage-explorer)
  * `winget install --id Microsoft.Azure.StorageExplorer`
* Install [mkcert](https://github.com/FiloSottile/mkcert) (locally trusted certificates for tools outside the dev proxy, which has its own local CA)
  * `winget install --id FiloSottile.mkcert`
* Install the [NuGet CLI](https://learn.microsoft.com/en-us/nuget/reference/nuget-exe-cli-reference)
  * `winget install --id Microsoft.NuGet`
* Install [WinDirStat](https://windirstat.net/)
  * `winget install --id WinDirStat.WinDirStat`
* Install [GitKraken](https://www.gitkraken.com/), then follow [gitkraken](../gitkraken/README.md)
  * `winget install --id Axosoft.GitKraken`
  * Pin GitKraken to the taskbar
* Install [Google Chrome](https://www.google.com/chrome/)
  * `winget install --id Google.Chrome`
  * Sign in, make it the default browser (Settings → Apps → Default apps), and pin it to the taskbar

### herdr

* Install [herdr](https://herdr.dev/tui/docs/install/) (PowerShell)
  * `powershell -ExecutionPolicy Bypass -c "irm https://herdr.dev/install.ps1 | iex"`
  * If endpoint security blocks that, run in Command Prompt: `curl.exe -fsSLo install.cmd https://herdr.dev/install.cmd && install.cmd && del install.cmd`
* Copy herdr config
  * `herdr/config.toml` -> `%APPDATA%\herdr\config.toml`
* Update herdr
  * `herdr update`
  * Re-copy the config afterwards if it changed in the repo

### herdr app

The [Herdr desktop app](https://herdr.dev/guide/) manages agents locally and in WSL (as an SSH machine). It runs alongside the herdr TUI above; both stay installed for now. Set up the WSL side first: [linux/README.md](../linux/README.md#herdr-app-windows--wsl).

* Install the app (it also installs herdr-core and then updates itself)
  * `powershell -c "irm https://releases.herdr.dev/app/install.ps1 | iex"`
* Copy the app config (start the app once first, so it creates the folder; it applies changes while running)
  * `herdr-app/settings.json` -> `%USERPROFILE%\.config\herdr-app\settings.json`
  * `herdr-app/themes/dracula.json` -> `%USERPROFILE%\.config\herdr-app\themes\dracula.json` (`settings.json` picks this theme)
  * `herdr-app/mods/tab-autoname/` -> `%USERPROFILE%\.config\herdr-app\mods\tab-autoname\`
    * Names tabs after the work in them, e.g. `Fix login bug (shop ⎇ ABC-142)` for an agent or `.dotfiles ⎇ feature/ps-sync` for a shell. Tabs you name yourself are left alone; to hand one back, clear its name (`herdr-app do tab.rename --id <tab> --name ""`).
    * It's [herdr-tab-autoname](https://github.com/OliverRC/herdr-tab-autoname) at commit `3030a5b`, with one change in `names.js` so folder names and `~` work for Windows paths and for another machine's home (WSL's). To update, copy the newer `mods/tab-autoname/` over it and put that change back.
  * `herdr-app/layouts/my-main.json` -> `%USERPROFILE%\.config\herdr-app\layouts\my-main.json`, then switch to it (`ctrl-shift-l`, or `herdr-app do layout.switch --name my-main`)
    * A copy of Herdr's `main` layout (version 0.1.14) with an invisible block that runs `tab-autoname`: a mod only runs while a layout shows it, and Herdr's own layouts are read-only. The copy doesn't get Herdr's later changes to `main`; to take them, clone `main` again (`herdr-app do layout.clone --name main --as my-main`, after moving the old file aside) and add the root's `floating` entry back.
  * Everything else in that folder is Herdr's own or this machine's state. `keys.json` is left out until a shortcut is changed: Herdr only adds new default shortcuts to a `keys.json` nobody has edited.
  * A file the app rejects is reported in `<name>.error` beside it (e.g. `settings.error`)
* Create an SSH key just for WSL, with no passphrase (Herdr's background reconnects can't type one; the key only works against the localhost-only sshd in WSL; with Tailscale's port 2222 forward, that sshd is also reachable from your tailnet, see [tailscale/README.md](../tailscale/README.md#ssh-to-wsl))
  * From PowerShell 7: `ssh-keygen -t ed25519 -N '' -C windows-to-wsl-herdr -f $env:USERPROFILE\.ssh\id_ed25519_wsl`
  * Windows PowerShell 5 drops the empty `-N` argument and ssh-keygen waits for a passphrase, so use PowerShell 7 (or run `ssh-keygen.exe` from WSL)
  * Add `id_ed25519_wsl.pub` to WSL's `~/.ssh/authorized_keys` (see the linux steps)
* Add a host for the distro to `%USERPROFILE%\.ssh\config`, named `<distro>-wsl` in lowercase (herdr names a machine after its host, and its names allow only `a-z 0-9 - _ .`)

  ```
  Host debian-wsl
    HostName 127.0.0.1
    Port 2222
    User <WSL user>
    IdentityFile ~/.ssh/id_ed25519_wsl
    IdentitiesOnly yes
  ```

  * Use `127.0.0.1`, not `localhost`: Windows tries `::1` first and WSL only forwards IPv4, so herdr-core fails with `banner exchange: Connection to UNKNOWN port -1: Connection refused`
* Check `ssh debian-wsl` logs in without a prompt (the first run trusts the host key)
* In the app, add a machine and pick `debian-wsl` from the SSH config list
* After `wsl --shutdown`, the machine shows as unreachable and reconnects on its own once WSL is running again

### dev proxy

One always-on Caddy service gives each dev server, on Windows or in WSL, a name like `myapp.localhost`, and a public name through a tunnel: see [dev-proxy/README.md](../dev-proxy/README.md). If this machine also runs IIS, the two take turns on ports 80 and 443 ([If you also use IIS](../dev-proxy/README.md#if-you-also-use-iis)).

### tailscale (optional, personal)

To reach this machine, its WSL distro and its dev servers from your phone or other computers, set up Tailscale and Windows' OpenSSH server: see [tailscale/README.md](../tailscale/README.md). The app's own connection to WSL above stays on `127.0.0.1:2222` and doesn't use Tailscale.

### claude code

* See [Claude Code → Windows](../claude/README.md#windows). It runs alongside the WSL install without clashing.
