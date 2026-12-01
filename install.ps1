#!/usr/bin/env pwsh

<#
.SYNOPSIS
Automates the setup described in linux/README.md (Debian) and windows/README.md. Idempotent — safe to run
multiple times.

.DESCRIPTION
Runs the retire steps, installs the tools, applies the dotfiles with sync.ps1 and runs the setup actions.

.PARAMETER SkipRetire
Skips the retire steps.
#>
[CmdletBinding(SupportsShouldProcess)]
param([switch]$SkipRetire)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# The repo is this script's own clone unless DOTFILES_REPO says otherwise; the modules read it from there.
if (-not $env:DOTFILES_REPO) { $env:DOTFILES_REPO = $PSScriptRoot }

Import-Module "$PSScriptRoot/lib/Common.psm1"
Import-Module "$PSScriptRoot/lib/Tools.psm1"
Import-Module "$PSScriptRoot/lib/Retire.psm1"
Import-Module "$PSScriptRoot/lib/Setup.psm1"
Import-Module "$PSScriptRoot/lib/Winget.psm1"
Import-Module "$PSScriptRoot/lib/WindowsPackages.psm1"
Import-Module "$PSScriptRoot/lib/WindowsEnvironment.psm1"
Import-Module "$PSScriptRoot/lib/WindowsTools.psm1"

Set-DryRun ([bool]$WhatIfPreference)
# -WhatIf would otherwise reach the cmdlets inside the modules. The modules check the dry-run flag instead.
$WhatIfPreference = $false
# On a fresh machine the shell that started this script predates the tools, so its PATH lacks their folders;
# later steps (skip checks, setup actions) need to find what earlier steps installed.
foreach ($dir in Get-ToolBinDirectories) { Add-PathEntry $dir }

# ---------- Sections ----------

function Update-System {
  Write-Status 'Updating system packages...'
  Invoke-Step 'sudo apt update'
  Invoke-Step 'sudo apt upgrade -y'
  Write-Ok 'System packages updated'
}

function Install-Packages {
  Write-Status 'Installing base packages...'
  $packages = 'build-essential', 'curl', 'fonts-jetbrains-mono', 'libnss3-tools', 'jq', 'python-is-python3', 'python3', 'unzip', 'wget'
  # sshd lets the Windows Herdr app reach a WSL distro (see the sshd setup action)
  if (Test-Wsl) { $packages += 'openssh-server' }
  $missing = @($packages | Where-Object { -not (Test-AptInstalled $_) })
  if (-not $missing.Count) {
    Write-Skip 'All base packages are already installed'
    return
  }
  Invoke-Step "sudo apt install -y $($missing -join ' ')"
  Write-Ok 'Base packages installed'
}

function Install-Starship {
  Write-Status 'Installing Starship...'
  if (Test-Command starship) {
    Write-Skip 'Starship is already installed'
    return
  }
  Invoke-Step 'curl -sS https://starship.rs/install.sh | sh -s -- -y'
  Write-Ok 'Starship installed'
}

function Install-Superfile {
  Write-Status 'Installing superfile...'
  if (Test-Command spf) {
    Write-Skip 'superfile is already installed'
    return
  }
  Invoke-Step 'bash -c "$(curl -sLo- https://superfile.dev/install.sh)"'
  Write-Ok "superfile installed (run 'spf' to start)"
}

function Install-Herdr {
  Write-Status 'Installing herdr...'
  if (Test-Command herdr) {
    Write-Skip 'herdr is already installed'
    return
  }
  Invoke-Step 'curl -fsSL https://herdr.dev/install.sh | sh'
  Write-Ok "herdr installed (run 'herdr' to start)"
}

# The Herdr desktop app's runtime. On every Linux machine, not just WSL: any of them can be added as a
# machine in the app.
function Install-HerdrCore {
  Write-Status 'Installing herdr-core...'
  if ([IO.File]::Exists((Get-HerdrCorePath))) {
    Write-Skip 'herdr-core is already installed'
    return
  }
  Invoke-Step 'curl -fsSL https://releases.herdr.dev/core/install.sh | sh'
  Write-Ok 'herdr-core installed'
}

function New-ProjectsDirectory {
  Write-Status 'Creating ~/projects directory...'
  $dir = "$(Get-HomeDir)/projects"
  if ([IO.Directory]::Exists($dir)) {
    Write-Skip '~/projects directory already exists'
    return
  }
  Invoke-Step "mkdir -p $(ConvertTo-ShellArgument $dir)"
  Write-Ok '~/projects directory created'
}

function Install-GitKraken {
  Write-Status 'Installing GitKraken...'
  if (Test-AptInstalled gitkraken) {
    Write-Skip 'GitKraken is already installed'
    return
  }
  Invoke-Step "wget -O /tmp/gitkraken-amd64.deb $GitKrakenDebUrl && sudo apt install -y /tmp/gitkraken-amd64.deb"
  Write-Ok 'GitKraken installed'
  Write-Warn "Run 'gitkraken' and follow setup steps in gitkraken/README.md"
}

function Install-Node {
  Write-Status 'Installing fnm and Node (latest LTS)...'
  if (Test-Command fnm) {
    Write-Skip 'fnm is already installed'
    return
  }
  # --skip-shell: bash/.bashrc (applied by sync) already sets up fnm, so the installer must not append to it
  Invoke-Step 'curl -fsSL https://fnm.vercel.app/install | bash -s -- --skip-shell'
  if (Test-DryRun) {
    Write-Dry 'fnm install <latest LTS> && fnm default <latest LTS>'
    Write-Ok 'fnm and Node (latest LTS) installed'
    return
  }
  $lts = Get-LatestNodeLts
  if (-not $lts) {
    Write-Warn "Couldn't find the latest Node LTS — run 'fnm install --lts' later"
    return
  }
  Invoke-Step "fnm install $lts && fnm default $lts"
  Write-Ok "fnm and Node $lts installed"
}

# On Windows, winget installs uv (Windows' package list).
function Install-Uv {
  Write-Status 'Installing uv...'
  if (Test-Command uv) {
    Write-Skip 'uv is already installed'
    return
  }
  # UV_NO_MODIFY_PATH: uv goes in ~/.local/bin, which bash/.bashrc (applied by sync) already puts on PATH
  Invoke-Step 'curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh'
  Write-Ok 'uv installed'
}

# The latest Python, with plain python and python3 commands in ~/.local/bin, on both OSes.
function Install-UvPython {
  Write-Status 'Installing Python with uv...'
  # In a dry run uv may be one of the tools still to install, so the step is shown either way.
  if (-not (Test-DryRun) -and -not (Test-Command uv)) {
    Write-Skip 'uv is not installed — skipping'
    return
  }
  Invoke-Step 'uv python install --default --preview-features python-install-default'
  Write-Ok 'The latest Python is installed'
  if ($IsWindows -and (Test-PythonStoreAlias)) {
    Write-Warn "python runs the Microsoft Store's alias, not uv's Python — turn off the python.exe and python3.exe app execution aliases (see windows/README.md)"
  }
}

# On Windows, winget installs pnpm (Windows' package list).
function Install-Pnpm {
  Write-Status 'Installing pnpm...'
  if (Test-Command pnpm) {
    Write-Skip 'pnpm is already installed'
    return
  }
  # PNPM_NO_MODIFY_PATH: bash/.bashrc (applied by sync) already sets PNPM_HOME and puts it on PATH
  Invoke-Step 'curl -fsSL https://get.pnpm.io/install.sh | env PNPM_NO_MODIFY_PATH=1 sh -'
  Write-Ok 'pnpm installed'
}

function Install-Chrome {
  Write-Status 'Installing Google Chrome...'
  if (Test-AptInstalled google-chrome-stable) {
    Write-Skip 'Google Chrome is already installed'
    return
  }
  Invoke-Step 'wget -O /tmp/google-chrome-stable_current_amd64.deb https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb && sudo apt install -y /tmp/google-chrome-stable_current_amd64.deb'
  Write-Ok 'Google Chrome installed'
}

function Install-Aspire {
  Write-Status 'Installing Aspire CLI...'
  # Only the install script's location counts, so every machine installs Aspire the same way
  # (a .NET global tool install is removed by the retire steps)
  if ([IO.File]::Exists("$(Get-HomeDir)/.aspire/bin/aspire")) {
    Write-Skip 'Aspire CLI is already installed'
    return
  }
  # --skip-path: ~/.bashrc is managed by sync, so PATH is set there instead of letting the installer append to it
  Invoke-Step 'curl -sSL https://aspire.dev/install.sh | bash -s -- --skip-path'
  Write-Ok 'Aspire CLI installed'
}

function Test-OpencodeV2 {
  if (-not (Test-Command opencode)) { return $false }
  $PSNativeCommandUseErrorActionPreference = $false
  # Anchored to the start of the version ("opencode v2.2.6"), so the "2." in "v1.12.0" doesn't count
  [bool]((opencode --version 2>$null) -match '(^|\s)v?2\.')
}

function Install-Opencode {
  Write-Status 'Installing opencode...'
  if (Test-OpencodeV2) {
    Write-Skip 'opencode v2 is already installed'
    return
  }
  if (Test-Command opencode) {
    Write-Warn 'opencode v1 detected — the installer will replace it with v2'
  }
  # --no-modify-path: bash/.bashrc (applied by sync) already adds ~/.opencode/bin to PATH
  Invoke-Step 'curl -fsSL https://opencode.ai/v2/install | bash -s -- --no-modify-path'
  Write-Ok 'opencode installed'
}

function Install-ClaudeCode {
  Write-Status 'Installing Claude Code...'
  if (Test-Command claude) {
    Write-Skip 'Claude Code is already installed'
    return
  }
  Invoke-Step 'curl -fsSL https://claude.ai/install.sh | bash'
  Write-Ok 'Claude Code installed'
  Write-Warn "Run 'claude' and follow the sign-in steps — see claude/README.md"
}

# Runs in this terminal, not redirected, so sync can prompt. With no state yet, the first apply backs up
# files that differ from the repo (e.g. Debian's default ~/.bashrc) and replaces them.
function Sync-Dotfiles {
  $arguments = @('-NoPull')
  if (-not [IO.Directory]::Exists((Get-StateDir))) { $arguments += '-InitialApply' }
  if (Test-DryRun) { $arguments += '-WhatIf' }
  & pwsh -NoProfile -File "$PSScriptRoot/sync.ps1" @arguments
  if ($LASTEXITCODE -ne 0) {
    Write-Warn 'Dotfiles sync stopped — resolve the problem above, then run ./sync.ps1'
  }
}

function Install-WindowsPackages {
  Write-Status 'Installing Windows packages with winget...'
  Install-WingetPackages @(Get-WindowsPackages)
  # winget's installers add to the machine and user PATH, which this process doesn't see until it's re-read.
  Update-ProcessPath
}

function Invoke-Retire {
  if ($SkipRetire) {
    Write-Skip 'Skipping retire steps (-SkipRetire)'
  } else {
    Invoke-RetireSteps
  }
}

function Invoke-LinuxInstall {
  Start-SudoKeepAlive
  Invoke-Retire
  Update-System
  Install-Packages
  Install-Starship
  Install-Superfile
  Install-Herdr
  Install-HerdrCore
  New-ProjectsDirectory
  Install-GitKraken
  Install-Node
  Install-Uv
  Install-UvPython
  Install-Pnpm
  Install-Chrome
  Install-Aspire
  Install-Opencode
  Install-ClaudeCode
  Sync-Dotfiles
  Invoke-SetupActions
}

function Invoke-WindowsInstall {
  Invoke-Retire
  Install-WindowsPackages
  Install-DotnetSdks
  Install-Ruby
  Install-UvPython
  Set-FnmDefaultSystem
  Install-VsCodeExtensions
  Install-ClaudeCodeWindows
  Install-HerdrWindows
  Install-HerdrApp
  Sync-Dotfiles
  Invoke-SetupActions
}

# ---------- Main ----------

Write-Host ''
Write-Host "`e[1mdotfiles installer`e[0m"
if (Test-DryRun) { Write-Host "`e[0;34mDry-run mode — no changes will be made`e[0m" }
Write-Host ''

try {
  Assert-SupportedOs
  if ($IsWindows) { Invoke-WindowsInstall } else { Invoke-LinuxInstall }
} catch {
  Write-StopReason $_
  exit 1
}

Write-Host ''
Write-Host "`e[0;32m✨ `e[1mDone.`e[0m"
# This script's environment doesn't reach the user's shell, so they reload it to pick up aliases, fnm PATH,
# starship, etc.
Write-Host "`e[1m  → Open a new terminal to reload your shell.`e[0m"
exit 0
