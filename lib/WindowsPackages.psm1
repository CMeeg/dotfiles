Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# The programs every Windows machine gets from winget, in install order. Tools with installers of their own,
# and the versioned .NET SDKs and Ruby, are installed elsewhere.

function New-WindowsPackage {
  param([string]$Id, [string[]]$Arguments = @())
  [pscustomobject]@{ Id = $Id; Arguments = $Arguments }
}

function Get-WindowsPackages {
  # Git LFS, .git* config files opening in the default editor and .sh files running in Git Bash; --custom
  # passes the components to Git's installer.
  New-WindowsPackage 'Git.Git' '--custom', '/COMPONENTS="gitlfs,assoc,assoc_sh"'
  # The MSI: winget's default MSIX is per user, without remoting or all-users profiles.
  New-WindowsPackage 'Microsoft.PowerShell' '--installer-type', 'wix'
  New-WindowsPackage 'Microsoft.WindowsTerminal'
  New-WindowsPackage 'Starship.Starship'
  New-WindowsPackage 'DEVCOM.JetBrainsMonoNerdFont'
  New-WindowsPackage 'Microsoft.VisualStudioCode'
  New-WindowsPackage 'OpenJS.NodeJS.LTS'
  New-WindowsPackage 'Schniz.fnm'
  New-WindowsPackage 'pnpm.pnpm'
  New-WindowsPackage 'astral-sh.uv'
  New-WindowsPackage 'Microsoft.Aspire'
  New-WindowsPackage 'jqlang.jq'
  New-WindowsPackage 'Microsoft.AzureCLI'
  New-WindowsPackage 'Microsoft.Azd'
  New-WindowsPackage 'Docker.DockerDesktop'
  New-WindowsPackage 'AgileBits.1Password'
  New-WindowsPackage '7zip.7zip'
  New-WindowsPackage 'ScooterSoftware.BeyondCompare.5'
  New-WindowsPackage 'Microsoft.PowerToys'
  New-WindowsPackage 'Axosoft.GitKraken'
  New-WindowsPackage 'Google.Chrome'
  New-WindowsPackage 'Cloudflare.cloudflared'
  New-WindowsPackage 'FiloSottile.mkcert'
  New-WindowsPackage 'Microsoft.NuGet'
  New-WindowsPackage 'Microsoft.Azure.StorageExplorer'
  New-WindowsPackage 'WinDirStat.WinDirStat'
  # Its manifest depends on the WSL Windows feature, which winget only processes with administrator rights, so
  # without this an install or upgrade from a normal terminal fails (0x8A150019). WSL is already on any machine
  # this setup is for.
  New-WindowsPackage 'OctasoftLtd.WSLUI' '--skip-dependencies'
}

Export-ModuleMember -Function Get-WindowsPackages
