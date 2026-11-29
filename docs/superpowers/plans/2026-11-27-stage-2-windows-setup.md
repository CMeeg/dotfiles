# Stage 2: document the Windows setup

Date: 2026-11-27. Machine: the personal laptop (`C:\Users\cpmee`, Windows 11 Pro 10.0.26300, WSL distro `Debian`, Documents redirected to `%USERPROFILE%\OneDrive\Documents2`).

**Goal:** write down the full Windows setup, so the Stage 3 design pass (Windows in `install.ps1`, `update.ps1` and `dotfiles.json`) starts from a complete picture. Documentation and inventory only: nothing was installed, uninstalled, changed or copied on the machine. See [the design](../specs/2026-11-06-cross-platform-dotfiles-design.md), "Staging".

**How it was gathered:** read-only checks the owner approved as a list (`winget export`/`winget list`, `choco list`, `Get-Command`, version flags, `sc.exe query`/`qc`, `Get-Service`, registry reads, folder listings, and diffs of live config files against the repo with lines that might hold a secret filtered out), then `winget show --id <id> --exact` for each candidate id. The owner ran the Defender check (it needs an elevated prompt). Files that hold secrets weren't opened: `~/.claude/.credentials.json`, `%USERPROFILE%\.cloudflared\*.token`, the SSH private key, `%APPDATA%\.gitkraken`, VS Code's `mcp.json`.

**Results:** [`windows/README.md`](../../../windows/README.md) rewritten as the full manual setup in fresh-machine order, with winget throughout; [`wsl/README.md`](../../../wsl/README.md) updated (WSL UI via winget); [`vscode/extensions.txt`](../../../vscode/extensions.txt) added with every installed extension, for the owner to cut down; [`claude/README.md`](../../../claude/README.md): the Python step changed to the latest 3.x, and the Settings line that named a real user and pointed at the WSL clone rewritten; the oh-my-posh theme (`powershell/meeg.omp.json`) and the profile's commented-out oh-my-posh lines removed; `AGENTS.md` says which deferred list is for what; the global `CLAUDE.md`'s line-ending check replaced. A one-off cleanup script for this machine was prepared (see [Steps for the owner](#steps-for-the-owner-on-this-machine)).

## Decisions made by the owner (2026-11-27)

- **The repo is right** for `git/.gitconfig`, `herdr/.config/herdr/config.toml` and `vscode/settings.json`; the machine's copies are behind. `.wslconfig`'s missing `instanceIdleTimeout=-1` was a missed step, not a choice. The machine fixes are listed under [Steps for the owner on this machine](#steps-for-the-owner-on-this-machine).
- **opencode on Windows is not used** and won't be reinstalled for now: tidy its leftovers on this machine by hand, with no retire step. `windows/README.md`'s "opencode desktop" section is removed. opencode stays on Linux (the design's "opencode stays" decision is about Linux and is unchanged).
- **oh-my-posh and `meeg.omp.json` are replaced by Starship.** What's left of them is a retire candidate (see Addenda).
- **Keep, reinstalled with winget at the latest version:** pgAdmin, Ruby, Python 3, Node LTS as the system default Node (with fnm kept for projects that need other versions), pnpm, azd, Azure CLI, Beyond Compare, PowerToys, .NET SDKs 8, 9 and 10 (superseded below: supported SDKs only), JetBrains Mono (both the plain font and the Nerd Font), fnm.
- **Add to the guide:** 1Password, Docker Desktop, NextDNS.
- **The PowerShell profile goes to both** PowerShell 7 and Windows PowerShell.
- **Fonts from a single package** where possible, keeping both the plain and the Nerd Font version.
- **WSL UI from winget**, not the Microsoft Store (the owner avoids the Store where possible).
- **VS Code extensions:** list them all for now; the owner will cut the list down.
- **Corepack routing in the profile:** the owner doesn't remember why it was added and wants it reviewed (open question 6; answered below).

Second round, after the review (2026-11-27):

- **.NET: only supported SDKs** (supersedes "SDKs 8, 9 and 10" above). The guide installs `Microsoft.DotNet.SDK.10` only; an older SDK is installed when a project needs it.
- **Git, PowerShell 7 and Starship are kept explicitly**, not just implied by the guide.
- **GitHub CLI dropped** (never used; add it back if a use comes up). **7-Zip kept.**
- **Aspire CLI added to the guide**, with winget (`Microsoft.Aspire`, listed on [aspire.dev](https://aspire.dev/get-started/install-cli/)): the `aspire` local plugin's skills need it and never install it themselves. This machine has it from the install script (`%USERPROFILE%\.aspire\bin`).
- **Deferred lists:** items about this task go in this record's Addenda; anything unrelated goes in `TODO.md` (now in `AGENTS.md`).
- **In this task, not deferred:** the `claude/README.md` real-username line; retiring oh-my-posh; the other retire candidates and the opencode leftovers, as a one-off cleanup (not a `retire.ps1` step). The Chocolatey-installed candidates (Python 3.12 to 3.14, the Chocolatey Node, .NET 8 and 9 and the older .NET 10 feature bands) are left to Stage 3's Chocolatey removal, so Node keeps a system copy until winget's replaces it.
- **Corepack dropped on both OSes** (answers open question 6). The PowerShell profile no longer routes `npm`, `npx`, `pnpm`, `pnpx`, `yarn` and `yarnpkg` through `corepack`. pnpm is installed standalone: `pnpm.pnpm` with winget on Windows, and on Linux pnpm's own script with `PNPM_NO_MODIFY_PATH=1`, with `bash/.bashrc` adding `~/.local/share/pnpm/bin` (where pnpm keeps its executables) to `PATH` when it exists ([pnpm installation](https://pnpm.io/installation)). A project that pins a version in `packageManager` gets it from pnpm itself; a project that really needs Corepack can have it with `npm install -g corepack`.
- **Line-ending check:** the global `CLAUDE.md`'s `grep -c $'\r'` matched every line in Claude Code's Bash tool on this machine (it reported LF files as CRLF); replaced with a CR byte count.

Third round, after the work laptop's assessment (2026-11-28; its record is [2026-11-28-stage-2-windows-setup-work-laptop.md](./2026-11-28-stage-2-windows-setup-work-laptop.md)):

- **Settings kept from the work laptop, now in the repo:** Windows Terminal `opacity` 90 (was 80); in `vscode/settings.json`, `explorer.fileNesting.patterns`, `mssql.autoDisableNonTSqlLanguageService`, `mssql.connections` and `remote.autoForwardPortsSource: "hybrid"`. `"hybrid"` supersedes the 2026-11-27 decision that the repo (without it) was right; this machine's live files need these on their next copy.
- **Not in the guide:** Yarn 1 (used by a couple of work projects, being phased out) and the 1Password CLI (used with Docker Sandboxes for isolated agent environments, a separate project).
- **The work laptop's record stays while Stage 3 needs it, then is removed** (see Addenda).

Fourth round, from the owner's older setup notes in three GitHub gists (Windows dev machine setup notes, VS Code settings, Chocolatey installs; 2026-11-29):

- **Windows settings in the guide:** the development ones (File Explorer showing hidden files and extensions, clipboard history, `~/Projects` excluded from Windows Search) and the personal ones except the wallpaper slideshow. The gists' taskbar *Chat* item isn't in the guide, as current Windows 11 builds don't have it *(unverified on this build)*.
- **App settings in the guide:** PowerToys (Paste As Plain Text on `Ctrl+Shift+V`, PowerToys Run off), Command Palette (`Alt+Space`), Docker Desktop (WSL 2, GitHub sign-in, start at sign-in, no dashboard at start, the Disk Usage and Logs Explorer extensions), VS Code Workspace Trust for `~/Projects`, Chrome as the default browser, and pinning Chrome, Windows Terminal, VS Code and GitKraken to the taskbar (not Docker Desktop).
- **VS Code keybindings join the repo** as `vscode/keybindings.json` (the stylelint autofix on `Alt+Shift+F` for CSS, SCSS and Less), copied from this machine's live file, which matched the gist.
- **VS Code Settings Sync isn't in the guide;** how it fits with the repo's VS Code files is open question 18.
- **Git without File Explorer integration** (the gist installed it with `/NoShellIntegration`): the guide passes `/COMPONENTS="gitlfs,assoc,assoc_sh"` through winget's `--custom`, which also leaves out the Git Bash profile in Windows Terminal, as Git Bash isn't used interactively.
- **Added from the gist's optional Chocolatey list:** Azure Storage Explorer, mkcert, the NuGet CLI and WinDirStat (winget ids `Microsoft.Azure.StorageExplorer`, `FiloSottile.mkcert`, `Microsoft.NuGet`, `WinDirStat.WinDirStat`, and `Google.Chrome` for Chrome, checked with `winget show` on 2026-11-29). Left out: Agent Ransack, FileZilla, Hosts File Manager, JetBrains Toolbox, LINQPad, Papercut, PuTTY, Yarn, OpenSSH (built in). Dev Home (retired) and Dashlane (replaced by 1Password) aren't carried over.

## Inventory

"Managed" says whether `dotfiles.json` has an entry for the file today; every entry there has only a `linux` key. "This machine" compares the live file with the repo copy.

### Shell, prompt, terminal, fonts

| Tool | Installed today | winget id | Config → Windows target | Managed | After install | This machine |
|---|---|---|---|---|---|---|
| PowerShell 7 | Chocolatey `powershell-core` 7.6.9 (running 7.6.10) | `Microsoft.PowerShell` | — | — | — | — |
| PowerShell profile | — | — | `powershell/Microsoft.PowerShell_profile.ps1` → `$PROFILE` in pwsh 7 (`Documents\PowerShell\Microsoft.PowerShell_profile.ps1`) **and** Windows PowerShell (`Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1`); Documents is OneDrive-redirected here | no | first run installs Terminal-Icons 0.11.0 (`Install-Module -Scope CurrentUser`, into the OneDrive Documents) | pwsh 7: same apart from `if(` vs `if (`; Windows PowerShell: the same copy. Beside them: `Microsoft.PowerShell_profile - Copy.ps1`, `meeg.omp.json`, `meeg.omp - Copy.json`, `meeg.omp.json.bak`, `meeg.omp.png` |
| Windows Terminal | built in (MSIX), 1.25 | `Microsoft.WindowsTerminal` | `windows-terminal/settings.json` → `%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json` | no | default terminal set to Windows Terminal (`HKCU:\Console\%%Startup` `DelegationConsole`/`DelegationTerminal` hold GUIDs; that they are Terminal's is from memory, *unverified*) | same as JSON; the live file is in Terminal's own 4-space format, so a text diff shows every line |
| Starship | winget **and** Chocolatey (`starship`, `starship.install`), 1.27.0, in `C:\Program Files\starship\bin` | `Starship.Starship` | `starship/.config/starship.toml` → `%USERPROFILE%\.config\starship.toml` | Linux only | profile runs `starship init powershell` | same; `STARSHIP_CONFIG` not set |
| JetBrains Mono | Chocolatey `jetbrainsmono` 2.304, all users (`C:\Windows\Fonts`, 16 files) | **none** (`winget search 'JetBrains Mono'` finds nothing) | — | — | — | — |
| JetBrainsMono Nerd Font | by hand, per user (`%LOCALAPPDATA%\Microsoft\Windows\Fonts`): v3 `JetBrainsMonoNerdFont-Regular`, `…FontMono-Regular`, `…FontPropo-Regular` (registered as `JetBrainsMono NF`, `NFM`, `NFP`) plus 128 older v2 "Nerd Font Complete" files | `DEVCOM.JetBrainsMonoNerdFont` (3.3.0, MSI) | — | — | — | Terminal and VS Code ask for `JetBrainsMono Nerd Font` |
| oh-my-posh | gone; `C:\Program Files (x86)\oh-my-posh\bin` still on the machine `PATH` | — | none (`powershell/meeg.omp.json` removed from the repo) | no | — | machine leftovers in the one-off cleanup |

### Git

| Tool | Installed today | winget id | Config → Windows target | Managed | After install | This machine |
|---|---|---|---|---|---|---|
| Git for Windows | Chocolatey `git`, `git.install` 2.56.0.4 | `Git.Git` | `git/.gitconfig` → `%USERPROFILE%\.gitconfig` | Linux only | — | live file has no `[pull] rebase = true` (the repo is right). The installer's system config (`C:\Program Files\Git\etc\gitconfig`) sets `core.autocrlf=true`, `pull.rebase=false`, `init.defaultbranch=master`, `core.symlinks=false`, `http.sslbackend=openssl` and `credential.helper=manager`; without the global `pull.rebase`, `git pull` merges here |
| Credential helper | `manager` (Git Credential Manager), from the system config only | — | — | — | — | — |
| GitHub CLI | Chocolatey `gh` 2.103.3 | — (dropped) | — | — | — | not used; not in the guide |
| GitKraken | winget id matches (`Axosoft.GitKraken` 12.7.0), per user in `%LOCALAPPDATA%\gitkraken` | `Axosoft.GitKraken` | settings by hand (`gitkraken/README.md`); `%APPDATA%\.gitkraken` holds sign-in, not read | no | adds its marketplace and `gitkraken-hooks` plugin to `~/.claude/settings.json` | — |

### Node, Python and other runtimes

| Tool | Installed today | winget id | Config → Windows target | Managed | After install | This machine |
|---|---|---|---|---|---|---|
| Node.js | Chocolatey `nodejs`, `nodejs.install` 26.13.0 in `C:\Program Files\nodejs` (no Corepack: Node 25+ doesn't ship it) | `OpenJS.NodeJS.LTS` | — | — | `fnm default system` to make it the default *(unverified)* | fnm's default (22.13.1) wins in shells, as the profile runs `fnm env --use-on-cd` |
| fnm | Chocolatey `fnm` 1.39.0 | `Schniz.fnm` | — | — | profile runs `fnm env` and `fnm completions` | Nodes 16.20.2, 18.19.0, 20.12.2, 22.2.0, 22.11.0, 22.13.1 (default), and `system` |
| pnpm | Chocolatey `pnpm` 12.15.0 (`C:\ProgramData\chocolatey\bin\pnpm.exe`) | `pnpm.pnpm` (portable zip) | — | — | — | the profile no longer shadows it with a Corepack function |
| Python | Chocolatey `python`, `python3`, `python312` to `python315`, in `C:\Python31x\`, all on the machine `PATH` | `Python.Python.3.15` (also `Python.PythonInstallManager`, MSIX) | — | — | — | four versions; `python` is 3.15.2 |
| .NET SDKs | Chocolatey `dotnet-*` (8, 9 and 10, several feature bands each, with runtimes and desktop runtimes) | `Microsoft.DotNet.SDK.10` (supported SDKs only) | — | — | — | winget sees 11 SDKs; `dotnet --version` 10.0.404 |
| Ruby | Chocolatey `ruby`, `ruby.install` 3.4.12.1 (`C:\tools\ruby34`); also Ruby 3.3.6 from RubyInstaller (`C:\tools\ruby33`, on `PATH`, not in `choco list`) | `RubyInstallerTeam.Ruby.4.0` (or `RubyWithDevKit.4.0`) | — | — | — | open question 4 |
| jq | winget `jqlang.jq` 1.8.2 (portable, its own `PATH` entry) | `jqlang.jq` | — | — | — | Claude Code's `statusLine` needs it; `install.ps1` and `update.ps1` don't install it on Windows yet |
| Aspire CLI | install script (`%USERPROFILE%\.aspire\bin`, 13.1.2, on the user `PATH`) | `Microsoft.Aspire` | — | — | — | the guide now uses winget; this machine's script install would need removing first to switch (open question 15) |
| Deno | Chocolatey `deno` 2.9.8 (`C:\ProgramData\chocolatey\lib\deno` on the user `PATH`) | `DenoLand.Deno` | — | — | — | not kept |

### VS Code

| Tool | Installed today | winget id | Config → Windows target | Managed | After install | This machine |
|---|---|---|---|---|---|---|
| VS Code | per user (`%LOCALAPPDATA%\Programs\Microsoft VS Code`); winget matches `Microsoft.VisualStudioCode` 1.148.0; `code --version` printed 1.146.0, and `winget list` also shows an MSIX `Microsoft.VisualStudioCode_1.0.148.0` entry | `Microsoft.VisualStudioCode` | `vscode/settings.json` → `%APPDATA%\Code\User\settings.json` | no | install extensions from `vscode/extensions.txt` (63, the full installed list) | live file lacks `chat.commandCenter.enabled: false`, adds `remote.autoForwardPortsSource: "hybrid"` and six `json.schemaDownload.trustedDomains` variants (the repo is right). Also in `Code\User`: `keybindings.json`, `mcp.json` (not read), `chatLanguageModels.json`, `agent-sessions.code-workspace`; one profile folder, `builtin` |

### WSL

| Tool | Installed today | winget id | Config → Windows target | Managed | After install | This machine |
|---|---|---|---|---|---|---|
| WSL | `Microsoft.WSL` 3.0.5 (kernel 6.18.58.1) | `Microsoft.WSL` | `wsl/.wslconfig` → `%USERPROFILE%\.wslconfig` | no | `wsl --shutdown` after changing it | live file lacks `[general] instanceIdleTimeout=-1` (a missed step) |
| Debian | `Debian.Debian` 1.27.0.0, default distro, WSL 2 | `Debian.Debian` (source has 1.12.2.0) | — | — | linux setup in the distro | distros: `Debian`, `docker-desktop` |
| WSL UI | its own installer (`C:\Program Files\WSL UI`, 0.19.0), not the Store | `OctasoftLtd.WSLUI` | settings by hand (`wsl/README.md`), `%LOCALAPPDATA%\wsl-ui` | no | — | — |

### Tools in `windows/README.md` already

| Tool | Installed today | winget id | Config → Windows target | Managed | After install | This machine |
|---|---|---|---|---|---|---|
| herdr TUI | install script, 0.9.4-preview (`%USERPROFILE%\.herdr\packages\standalone\releases\<version>\`, that versioned folder on the user `PATH`) | — | `herdr/.config/herdr/config.toml` → `%APPDATA%\herdr\config.toml` (not `~/.config`) | Linux only | `herdr integration install claude` writes the Windows `SessionStart` hook (`~/.claude/hooks/herdr-agent-state.ps1`) | live file lacks `agent_panel_sort = "spaces"` (the repo is right) |
| Herdr app | install script (`%LOCALAPPDATA%\Programs\herdr-app` 0.1.18, also `…\Herdr`); herdr-core 0.1.22 in `%LOCALAPPDATA%\Programs\herdr-core`; both on the user `PATH` | — | `herdr-app/.config/herdr-app/` (`settings.json`, `themes/dracula.json`, `mods/tab-autoname/`, `layouts/my-main.json`) → `%USERPROFILE%\.config\herdr-app\` | no | SSH key, `Host debian-wsl`, add the machine in the app | all four the same |
| SSH | Windows' OpenSSH client; `sshd` running (Automatic); `ssh-agent` Disabled | — | `%USERPROFILE%\.ssh\config`: one host, `debian-wsl`; files `config`, `id_ed25519_wsl(.pub)`, `known_hosts(.old)` | no | — | matches the guide |
| Dev proxy | Caddy service `caddy`, Automatic, LocalSystem, `"C:\Program Files\Caddy\caddy.exe" run --config "C:\Program Files\Caddy\Caddyfile"` (the hardened set-up); sites `devtest.caddy`, `ports.caddy`, `tailnet.caddy`; no `C:\ProgramData\Caddy`, no per-user Caddy | — (manual zip, as `dev-proxy/README.md` says) | `dev-proxy/` | no | — | matches the guide |
| cloudflared | winget `Cloudflare.cloudflared` 2026.11.0 | `Cloudflare.cloudflared` | `%USERPROFILE%\.cloudflared\`: one token file (not read) | no | — | — |
| Tailscale | winget `Tailscale.Tailscale` 1.104.7, service Automatic | `Tailscale.Tailscale` | — | no | — | — |
| Claude Code | native install (`%USERPROFILE%\.local\bin\claude.exe`, 2.1.332) | — | `claude/.claude/settings.json` → `%USERPROFILE%\.claude\settings.json`; `claude/.claude/CLAUDE.md` → `%USERPROFILE%\.claude\CLAUDE.md` | Linux only | herdr hook; plugins | `CLAUDE.md` the same. `settings.json` differs only by the expected local entries: `CLAUDE_CODE_PLUGIN_DIRS` filled in as `C:/Users/cpmee/.dotfiles/...` (forward slashes), herdr's `SessionStart` hook, GitKraken's marketplace (`C:\\Users\\cpmee\\.claude\\plugins\\marketplaces\\gitkraken`) and `gitkraken-hooks@gitkraken` plugin |
| opencode desktop | not installed; leftovers only | — | `%USERPROFILE%\.config\opencode\opencode.jsonc` (just `$schema`), plus `node_modules`, `package.json`, `package-lock.json`, `bun.lock`, `.gitignore` there | Linux only | — | not used (owner's decision) |

### Added to the guide in this stage

| Tool | Installed today | winget id | Notes |
|---|---|---|---|
| 1Password | winget `AgileBits.1Password` | `AgileBits.1Password` | — |
| Docker Desktop | winget `Docker.DockerDesktop` 4.100.1 | `Docker.DockerDesktop` | adds the `docker-desktop` WSL distro |
| NextDNS | winget `NextDNS.NextDNS` 3.0.13 | `NextDNS.NextDNS` | the dev proxy guide's "DNS filters" steps apply |
| Azure CLI, azd | Chocolatey `azure-cli` 2.92.0, `azd` 1.37.300 | `Microsoft.AzureCLI`, `Microsoft.Azd` | — |
| Beyond Compare | Chocolatey `beyondcompare` 5.2.7 | `ScooterSoftware.BeyondCompare.5` | — |
| PowerToys | Chocolatey `powertoys` 0.102.3001 | `Microsoft.PowerToys` | its `bin` and `DSCModules` are on the machine `PATH` |
| pgAdmin | Chocolatey `pgadmin4` 9.19.0 | `PostgreSQL.pgAdmin` | — |

### Installed, not in the guide (personal or system)

7-Zip (Chocolatey, open question 1), Todoist (Chocolatey `todoist-desktop`; `Doist.Todoist`), Raindrop.io (MSIX), UGREEN NAS, Microsoft 365 Copilot, Teams, Outlook, OneDrive, Edge, Google Chrome (installed outside winget), Ruby 3.3, the Visual C++ and Windows App runtimes, and drivers.

### Windows settings, environment and `PATH`

- **Developer Mode:** off (`AllowDevelopmentWithoutDevLicense` isn't set).
- **Long paths:** on (`LongPathsEnabled = 1`). Git's `core.longpaths = true` in `.gitconfig` depends on it.
- **Default terminal:** Windows Terminal (see the Terminal row).
- **Defender exclusions:** none (the owner ran `Get-MpPreference | Select ExclusionPath, ExclusionProcess, ExclusionExtension` as administrator: empty).
- **Execution policy:** `LocalMachine` `RemoteSigned`; everything else undefined.
- **User environment variables (names):** `ChocolateyLastPathUpdate`, `ChocolateyToolsLocation`, `HC_INSTALLING`, `HERDR_INSTALLING`, `OneDrive`, `OneDriveConsumer`, `Path`, `TEMP`, `TMP`. `HC_INSTALLING` and `HERDR_INSTALLING` look like leftovers from the herdr installers.
- **Machine environment variables, beyond Windows' own:** `ChocolateyInstall`, `POWERSHELL_DISTRIBUTION_CHANNEL`.
- **User `PATH`:** herdr (its versioned folder), `.aspire\bin`, `WindowsApps` (twice), VS Code's `bin` and `bin\copilot-shim`, `chocolatey\lib\deno`, `gitkraken\bin`, `.dotnet\tools` (twice), `AppData\Roaming\npm`, `.local\bin` (Claude Code), herdr-app, herdr-core, jq's winget folder.
- **Machine `PATH`, beyond Windows' own:** `C:\tools\ruby34\bin`, `C:\tools\ruby33\bin`, `C:\Python312`–`C:\Python315` (each with `Scripts`), Azure CLI's `wbin`, `chocolatey\bin`, `oh-my-posh\bin` (missing), `dotnet`, `Azure Dev CLI`, `GitHub CLI`, `Git\cmd`, `nodejs`, PowerToys `DSCModules` and `bin`, `starship\bin`, `WSL`, `PowerShell\7`, `cloudflared`, `Tailscale`, Docker's `resources\bin`.

## Chocolatey to winget

This is the input for Stage 3's Chocolatey removal script. Every winget id was checked with `winget show --id <id> --exact` on 2026-11-27. "Keep" is the owner's 2026-11-27 decision; "—" means not kept.

`winget list` shows most Chocolatey-installed programs under a winget id with the source "winget" (e.g. Git, gh, Python, .NET, 7-Zip): winget recognises the installed program, which doesn't mean winget installed it. `choco list` is the true list of what Chocolatey manages. A removal script should expect `winget install` to report "already installed" for a program whose Chocolatey package was removed with `-n`/`--skip-autouninstaller`, and to install it again only if the program itself was uninstalled *(unverified: how each Chocolatey package's uninstall treats the program wasn't checked)*.

| Chocolatey package(s) | Version | winget id | Keep |
|---|---|---|---|
| `7zip`, `7zip.install` | 26.5.0 | `7zip.7zip` | yes |
| `azd` | 1.37.300 | `Microsoft.Azd` | yes |
| `azure-cli` | 2.92.0 | `Microsoft.AzureCLI` | yes |
| `beyondcompare` | 5.2.7.32913 | `ScooterSoftware.BeyondCompare.5` | yes |
| `deno` | 2.9.8 | `DenoLand.Deno` | — |
| `dotnet-8.0-sdk`, `dotnet-8.0-sdk-3xx`, `-4xx`, `dotnet-8.0-runtime`, `dotnet-8.0-desktopruntime` | 8.0.427 | `Microsoft.DotNet.SDK.8` (8.0.428; brings the runtimes) | — (out of support; install when a project needs it) |
| `dotnet-9.0-sdk`, `-1xx`, `-2xx`, `-3xx`, `dotnet-9.0-runtime`, `dotnet-9.0-desktopruntime` | 9.0.320 | `Microsoft.DotNet.SDK.9` (9.0.321) | — (out of support; install when a project needs it) |
| `dotnet-10.0-sdk`, `-1xx` to `-4xx`, `dotnet-10.0-runtime`, `dotnet-10.0-desktopruntime`, `dotnet`, `dotnet-sdk`, `dotnet-runtime`, `dotnet-desktopruntime` | 10.0.403 | `Microsoft.DotNet.SDK.10` (10.0.404) | yes, latest |
| `fnm` | 1.39.0 | `Schniz.fnm` | yes |
| `gh` | 2.103.3 | `GitHub.cli` | — |
| `git`, `git.install` | 2.56.0.4 | `Git.Git` | yes |
| `jetbrainsmono` | 2.304.0 | none | yes: open question 2 |
| `nodejs`, `nodejs.install` | 26.13.0 | `OpenJS.NodeJS.LTS` | yes |
| `pgadmin4` | 9.19.0 | `PostgreSQL.pgAdmin` | yes, latest |
| `pnpm` | 12.15.0 | `pnpm.pnpm` | yes |
| `powershell-core` | 7.6.9 | `Microsoft.PowerShell` | yes |
| `powertoys` | 0.102.3001 | `Microsoft.PowerToys` | yes |
| `python`, `python3`, `python312`, `python313`, `python314`, `python315` | 3.12.10 to 3.15.2 | `Python.Python.3.15` | yes, latest only |
| `ruby`, `ruby.install` | 3.4.12.1 | `RubyInstallerTeam.Ruby.4.0` | yes, latest (open question 4) |
| `starship`, `starship.install` | 1.27.0 | `Starship.Starship` | yes |
| `todoist-desktop` | 1.0.7 | `Doist.Todoist` | — (personal app) |
| `vcredist140`, `vcredist2015` | 14.51.36247 | `Microsoft.VCRedist.2015+.x64` | dependency: installed by whatever needs it |
| `dotnetfx` | 4.8.0 | none needed (part of Windows 11) | dependency |
| `KB2919355`, `KB2919442`, `KB2999226`, `KB3033929`, `KB3035131`, `KB3118401` | — | none (old Windows updates) | dependency |
| `chocolatey-*.extension` (5), `chocolatey` | — | none | removed with Chocolatey |

Left behind by Chocolatey for the script to consider: `C:\ProgramData\chocolatey` (and `bin` on the machine `PATH`), `C:\tools\ruby33`, `C:\tools\ruby34`, `ChocolateyInstall`, `ChocolateyLastPathUpdate` and `ChocolateyToolsLocation`, the user `PATH` entry `C:\ProgramData\chocolatey\lib\deno`, and the profile's block that imports `chocolateyProfile.psm1` (harmless once Chocolatey is gone, as it checks the path first).

## Steps for the owner on this machine

Each step was the owner's to run; what happened is under "What was done" below.

1. Bring the live files in line with the repo, which the owner said is right: add `[pull] rebase = true` to `%USERPROFILE%\.gitconfig`; add `agent_panel_sort = "spaces"` under `[ui]` in `%APPDATA%\herdr\config.toml`; apply `vscode/settings.json` to `%APPDATA%\Code\User\settings.json` (check `remote.autoForwardPortsSource`, which only the machine has, before overwriting).
2. Add `[general] instanceIdleTimeout=-1` to `%USERPROFILE%\.wslconfig` (copy `wsl/.wslconfig`), then `wsl --shutdown`.
3. Run the one-off cleanup, `cleanup-2026-11-27.ps1` (prepared in the session's scratch folder; not kept in the repo), from an administrator PowerShell 7: once without `-Apply` to preview, then with it. It removes the oh-my-posh `PATH` entry and moves its theme files and the `- Copy` profiles out of both Documents folders; moves the opencode leftovers (`%LOCALAPPDATA%\@opencode-aidesktop-updater`, `%APPDATA%\ai.opencode.desktop`, `%USERPROFILE%\.config\opencode`, `%USERPROFILE%\.local\share\opencode`, `%USERPROFILE%\.cache\opencode`); moves the unregistered Nerd Fonts v2 files; removes `HC_INSTALLING` and `HERDR_INSTALLING`; removes duplicate user `PATH` entries; and runs Ruby 3.3's own uninstaller. Everything it moves goes to `%LOCALAPPDATA%\dotfiles-cleanup-2026-11-27\`, with the earlier `PATH` and variable values in `env-backup.json`, so all of it except the Ruby uninstall can be undone; delete that folder once happy.
4. Review `vscode/extensions.txt` and cut it down to the extensions in use.
5. In WSL (its own clone, after pulling): `corepack disable pnpm`, then install pnpm as `linux/README.md` now says, and run `pwsh ./sync.ps1` for the `.bashrc` change. Whether `install.ps1` and `update.ps1` should install and update pnpm on Linux is open question 16.

### What was done (2026-11-28, checked with read-only checks the owner approved)

1. Done. `.gitconfig`, VS Code's `settings.json` (CRLF on the machine, as VS Code saves it; the same as the repo otherwise), `.wslconfig` and both profiles match the repo; `git config --show-origin --get pull.rebase` prints `true` from `.gitconfig`. herdr's `config.toml` has the same settings in a different order (`agent_panel_sort` after `status_indicators` under `[ui]`, which comes after `[theme]`).
2. Done (see 1).
3. Done, with two fix-ups:
   - Worked as intended: the oh-my-posh `PATH` entry and folder are gone, and its theme files and the `- Copy` profiles are in the backup folder; the five opencode folders are in the backup folder; the user `PATH` has no duplicates (14 entries); the machine `PATH` kept its five unexpanded `%…%` entries; Ruby 3.3's uninstaller ran and its `PATH` entry is gone.
   - The script's variable removal set `HC_INSTALLING` and `HERDR_INSTALLING` to an empty string instead of removing them (PowerShell passes `$null` to a .NET `string` parameter as `""`), and left its own `DOTFILES_CLEANUP_BROADCAST` the same way. Fixed by running `SetEnvironmentVariable(<name>, [NullString]::Value, 'User')` for all three (approved by the owner); all three are now unset.
   - The 128 Nerd Fonts v2 files weren't moved: the script found them registered under `HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts` (the earlier check matched only value names containing "JetBrains", so it missed how they're registered) and left them in place, as designed. See Addenda.
   - Ruby 3.3's uninstaller left `C:\tools\ruby33`; the owner deleted it.
4. Done. The owner cut the list to 55, uninstalled the 8 extensions dropped from it, and removed the `cSpell.*` settings from `vscode/settings.json` (and the live file), as `code-spell-checker` was one of them.
5. Done. `pnpm -v` works in WSL after the `.bashrc` fix (`$PNPM_HOME/bin` on `PATH`, not `$PNPM_HOME`).

The backup folder, `%LOCALAPPDATA%\dotfiles-cleanup-2026-11-27\`, is still there for the owner to delete once happy.

## Open questions for the Stage 3 design pass

1. ~~**Not in the keep list:** GitHub CLI, 7-Zip, the Aspire CLI.~~ Answered 2026-11-27: GitHub CLI dropped, 7-Zip kept, Aspire CLI added with winget.
2. *Answered 2026-11-29 in the spec's "Stage 3 design", tools on Windows.* **Plain JetBrains Mono has no winget package.** `DEVCOM.JetBrainsMonoNerdFont` covers the Nerd Font. The plain font needs a custom installer step (JetBrains' release zip, installed per user) or a choice to use the Nerd Font everywhere (GitKraken is the only user of the plain name in the repo's docs). The owner asked for a single package if possible; there isn't one. The work laptop has only the DEVCOM package (96 files, including the `NL` no-ligatures variants) and no plain JetBrains Mono, with nothing missing, which supports using the Nerd Font everywhere.
3. *Answered 2026-11-29 in the spec's "Stage 3 design", tools on Windows.* **"Latest" with per-version winget ids.** Python (`Python.Python.3.<minor>`), Ruby (`RubyInstallerTeam.Ruby.<major>.<minor>`) and the .NET SDKs (`Microsoft.DotNet.SDK.<major>`) have one id per version line, so "latest" means picking the newest id (e.g. from `winget search`) rather than `winget upgrade`. Does `update.ps1` move to a newer line by itself, and are older lines left installed (as Linux leaves old Node versions)? `Python.PythonInstallManager` is Python's own newer installer route; if PEP 773 ends the traditional installer after 3.15 *(unverified)*, it's needed from 3.16 rather than an option. For .NET the owner chose supported SDKs only (today just 10; .NET 8 and 9 reached end of support on 2026-11-10, [announcement](https://devblogs.microsoft.com/dotnet/dotnet-8-9-end-of-support/)), so the scripts need a way to follow the support policy: add a new major when it ships, and stop installing one when it goes out of support.
4. *Answered 2026-11-29 in the spec's "Stage 3 design", tools on Windows.* **Ruby: plain or with DevKit?** `RubyInstallerTeam.Ruby.4.0` matches what's installed today (no MSYS2); `RubyWithDevKit.4.0` is needed for gems with native extensions. Why Ruby is installed wasn't asked.
5. *Answered 2026-11-29 in the spec's "Stage 3 design", tools on Windows.* **System Node and fnm.** Windows will have winget's Node LTS as the system default, with `fnm default system` *(unverified)*, while Linux uses fnm with the latest LTS as its default. Is the difference wanted, and does `update.ps1` move fnm's default on Windows?
6. ~~**Corepack in the PowerShell profile.**~~ Answered 2026-11-27: dropped on both OSes (see the second-round decisions). Background: Node 25 and later don't ship Corepack ([Node.js docs](https://nodejs.org/download/release/v25.8.0/docs/api/corepack.html); the TSC vote, [nodejs/TSC#1697](https://github.com/nodejs/TSC/pull/1697), 2025-03-19); it isn't deprecated and stays installable from npm.
7. *Answered 2026-11-29 in the spec's "Stage 3 design" (apply writes forward slashes; copy-back recognises all three forms).* **Windows forms of the placeholders.** On this machine Claude Code holds the clone's path with forward slashes (`C:/Users/cpmee/.dotfiles/...` in `CLAUDE_CODE_PLUGIN_DIRS`, as sync on Linux would write it), and GitKraken writes JSON-escaped backslashes (`C:\\Users\\cpmee\\...`). The design names `C:\Users\<user>` and `C:\\Users\\<user>`; the forward-slash form is a third one.
8. *Answered 2026-11-29 in the spec's "Stage 3 design" (two entries for the profile, `@DOCUMENTS@` in targets).* **Windows targets that aren't under home in the same place:** herdr's config is `%APPDATA%\herdr\config.toml` (Linux: `~/.config/herdr/`); Windows Terminal's is under `%LOCALAPPDATA%\Packages\…`; the PowerShell profile has two targets and lives in Documents, which OneDrive can redirect (use `[Environment]::GetFolderPath('MyDocuments')` or `$PROFILE`, not `~/Documents`). The manifest allows one target per OS key, so the profile needs a design call (two entries for one source, or a list of targets).
9. *Answered 2026-11-29 in the spec's "Stage 3 design": they become windows-only entries.* **Windows-only entries:** `windows-terminal/settings.json`, `powershell/…profile.ps1`, `vscode/settings.json` and `vscode/keybindings.json` (VS Code in WSL uses the Windows settings), `wsl/.wslconfig` and the Herdr app files would be manifest entries with only a `windows` key. They're reference configs today.
10. *Answered 2026-11-29 in the spec's "Stage 3 design": the repo stores the file in the tool's format.* **Files a tool rewrites in its own format.** Windows Terminal saves `settings.json` with 4-space indents and its own key order, so sync's line-based merge would see every line as changed after Terminal touches it. Options: store the repo copy in Terminal's format, or accept the noise.
11. *Answered 2026-11-29 in the spec's "Stage 3 design": the scripts run non-elevated, installers prompt for themselves, and the admin settings share one elevated prompt.* **Admin prompts.** Several winget packages install for all users (PowerShell, Git, Node, Tailscale, cloudflared, Docker Desktop and others; Python installs per user through winget, as on the work laptop) and ask for elevation, and the long-paths registry value needs administrator rights, so `install.ps1` on Windows can't run unattended. How should it handle that?
12. *Answered 2026-11-29 in the spec's "Stage 3 design", tools on Windows.* **The herdr TUI's `PATH` entry names its version folder** (`…\releases\0.9.4-preview…`). Whether `herdr update` rewrites it wasn't checked.
13. *Answered 2026-11-29: the Windows package list installs Git and jq (spec, "Stage 3 design").* **The statusLine on Windows** needs Git Bash and jq; the scripts install neither on Windows yet.
14. *Answered 2026-11-29 in the spec's "Stage 3 design", tools on Windows.* **WSL itself:** `wsl/README.md` keeps `wsl --install` (it installs the WSL package and enables the Windows features it needs) rather than `winget install --id Microsoft.WSL`. Which one Stage 3 uses is open.
15. *Answered 2026-11-29 in the spec's "Stage 3 design", tools on Windows.* **Aspire CLI: script or winget.** Linux installs it with the script (`--skip-path`); the Windows guide now uses `Microsoft.Aspire`, and this machine has a script install in `%USERPROFILE%\.aspire\bin`. Does Windows switch to winget (removing the script install, which has no uninstaller listed), and how does it update: aspire.dev doesn't say whether `aspire update --self` works for winget or script installs.
16. *Answered 2026-11-29 in the spec's "Stage 3 design", tools on Windows.* **pnpm in the scripts.** `install.ps1` and `update.ps1` don't install pnpm on Linux (it was a manual `corepack enable` step, now pnpm's standalone script). Should they install it, and update it with `pnpm self-update`, as they do fnm?
17. *Answered 2026-11-29 in the spec's "Stage 3 design".* **From the work laptop** (details in [its record](./2026-11-28-stage-2-windows-setup-work-laptop.md), "Questions for the owner" and Decisions): `HOME` isn't set on Windows, but `Get-HomeDir` in `lib/Common.psm1` reads `$env:HOME`; per-machine values in managed files (git `user.email`, Terminal's `startingDirectory`, a possible `@PROJECTS@` placeholder, name *provisional*); a general way to provide secrets such as a package-feed token (PowerShell profile by default, a Windows variable where a program needs one); which Nerd Font names the configs use (`JetBrainsMono Nerd Font` or `JetBrainsMono NF`/`NFM`); and Terminal's Debian profile, whose `guid` and `source` depend on how Debian was installed.
18. *Answered 2026-11-29 in the spec's "Stage 3 design": turn off Settings, Keyboard Shortcuts and Extensions in Settings Sync where it's on.* **VS Code Settings Sync.** The older setup notes signed in to Settings Sync with GitHub. If it's on, it syncs settings, keybindings and extensions between machines itself, competing with `vscode/settings.json`, `vscode/keybindings.json` and `vscode/extensions.txt`. Turn it off once sync manages these files, or limit it to what the repo doesn't manage. Whether it's on today on either machine wasn't checked.

## Addenda

- **Update or remove the owner's setup-notes gists** once this project is done (owner, 2026-11-29): the Windows dev machine setup notes, the VS Code settings and the Chocolatey installs. They still describe Chocolatey, oh-my-posh and the old profile; point them at this repo or delete them. This is on GitHub, so it's the owner's to do.
- **Remove the work laptop's record** (`2026-11-28-stage-2-windows-setup-work-laptop.md`) once Stage 3 no longer needs it (owner, 2026-11-28).
- **Live files on both laptops are left for Stage 3's scripts to apply** (owner, 2026-11-28): Windows Terminal's and VS Code's `settings.json` (the kept work-laptop settings), `%USERPROFILE%\.claude\CLAUDE.md`, and the work laptop's own remaining steps (long paths on, the same leftovers cleanup as this machine). They're not copied by hand now; the Stage 3 implementation should bring each one in line, and its testing can check them.
- ~~**`claude/README.md` names a real user and reaches across environments.**~~ Done 2026-11-27 (the owner took it into this task): the line now says the Windows clone is separate and names no user.
- ~~**oh-my-posh as a retire step.**~~ Done 2026-11-27 as a one-off, not a `retire.ps1` step: the repo's `powershell/meeg.omp.json` and the profile's commented-out lines are removed; the machine's leftovers are in the one-off cleanup (step 3 of [Steps for the owner](#steps-for-the-owner-on-this-machine)). `vscode/settings.json` still trusts oh-my-posh's schema domain, which is harmless.
- **Other retire candidates found on this machine** (2026-11-27). In the one-off cleanup: Ruby 3.3, the 128 unregistered Nerd Fonts v2 files, the `HC_INSTALLING` and `HERDR_INSTALLING` user variables, and the duplicate user `PATH` entries (`WindowsApps`, `.dotnet\tools`). **Deferred to Stage 3's Chocolatey removal** (owner's decision): Python 3.12 to 3.14, the Chocolatey Node, .NET 8 and 9, and the older .NET 10 feature bands. *Designed 2026-11-29 (spec, "Stage 3 design", Chocolatey removal): the Pythons and the older .NET SDKs are removed; the Node in `C:\Program Files\nodejs` is kept and handed to winget (`OpenJS.NodeJS.LTS`) rather than reinstalled.*
- **opencode leftovers on Windows** (owner's decision, 2026-11-27): in the one-off cleanup on this machine only, no retire step. Done 2026-11-28.
- **The Nerd Fonts v2 files are still installed** (2026-11-28). The 128 files are registered fonts, so the cleanup left them. They can be removed as fonts (Settings → Personalization → Fonts, or uninstalling them, which unregisters them), as long as nothing still asks for a v2 family name; the repo's configs ask for `JetBrainsMono Nerd Font`, which the v3 files provide. Owner's call. **Check before removing them:** the older setup notes say v3 "was not working (name changes)", which is why v2 was installed, so on this machine `JetBrainsMono Nerd Font` may be matching the v2 files rather than the three v3 ones. Remove them only after checking Terminal and VS Code with v3 alone (the work laptop has only v3; whether its configs' names work is its open question 11).
- *Answered 2026-11-29 in the spec's "Stage 3 design" (sync reads CRLF as LF when comparing and copying back, and writes the repo's LF).* **Live files on Windows can be CRLF** (2026-11-28): VS Code saved `settings.json` with CRLF, while the repo is LF. Stage 3's sync on Windows has to compare them without treating every line as changed (as `git diff --ignore-cr-at-eol` does), and decide which line endings it writes. This goes with open question 10.

## Running this assessment on another machine

To compare another Windows machine (e.g. the work laptop) with this one, give an agent there this prompt, after pulling the repo on that machine:

> Read `docs/superpowers/plans/2026-11-27-stage-2-windows-setup.md` in this repo, which records the Windows setup on another machine (the personal laptop), and `AGENTS.md`. Do the same read-only inventory on this machine and write it to `docs/superpowers/plans/<today>-stage-2-windows-setup-<machine>.md`, using the same sections and tables, and add a section comparing this machine with the personal laptop: tools on one and not the other, different install routes (winget, Chocolatey, script, Store), different versions where it matters, and config files that differ from the repo here but not there (or the other way round). Guardrails: this machine is live and may be managed by an employer, so install, uninstall, update or change nothing, and edit nothing outside the repo; send every check, even read-only ones (`winget list`, `choco list`, reading config files under `%USERPROFILE%` or `%APPDATA%`, the registry, fonts, services), to me first as one numbered list and run them only once I approve; anything needing an admin prompt is mine to run. Never read or print tokens, keys or credentials (`~/.secrets`, SSH private keys, `.git-credentials`, credential-manager entries, `*.token` files, token values in config files or environment variables): report only that a setting exists and its name. Diff config files against the repo after filtering out lines that might hold a secret; don't copy anything in either direction. List environment variables and `PATH` entries without values beyond the directory paths, with my home folder shown as `%USERPROFILE%`. Don't stage, commit, push, stash, pull or switch branches. This repo is personal and may be public: don't record anything specific to the employer (internal tool or package-feed names, domains, host names, management or security policies); list such items as "employer-managed" and ask me before writing any of them down. Outside `docs/superpowers/plans/`, use placeholders such as `<user>`, `<host>` and `<distro>`. If `winget` asks to accept a source agreement, stop and ask me, as accepting it is mine. Markdown: no hard wrapping. Ask me about anything only I can answer, such as why something is installed or whether a difference is deliberate, and leave the changes in the working tree for me to review.
