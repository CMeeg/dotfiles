Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot/Common.psm1"

# Installs and upgrades a list of winget packages, each @{ Id; Arguments }, under the caller's heading. Every
# call names the winget source and accepts its agreement, so a fresh machine's first call doesn't stop at the
# Microsoft Store source's prompt.

$script:NoPackagesFound = 0x8A150014
$script:NoApplicableUpdate = 0x8A15002B
$script:QuietArguments = '--exact', '--source', 'winget', '--accept-package-agreements', '--accept-source-agreements', '--silent'

function Format-WingetExitCode {
  param([int]$Code)
  '0x{0:X8}' -f $Code
}

# winget comes with Windows 11 as part of App Installer, but a fresh or stripped-down install (e.g. Windows
# Sandbox) may not have it yet.
function Test-WingetAvailable {
  [OutputType([bool])]
  param([string]$Action)
  if (Test-Command winget) { return $true }
  Write-Warn "winget isn't installed, so no Windows packages were $Action — install App Installer from the Microsoft Store, then run this script again"
  $false
}

# Whether winget lists the package as installed, by whatever installed it. A read-only lookup, so it runs in
# dry-run too, and a preview shows what would be installed.
function Test-WingetInstalled {
  [OutputType([bool])]
  param([Parameter(Mandatory)][string]$Id)
  $PSNativeCommandUseErrorActionPreference = $false
  winget list --id $Id --exact --source winget --accept-source-agreements *> $null
  $code = $LASTEXITCODE
  if ($code -eq 0) { return $true }
  if ($code -eq $script:NoPackagesFound) { return $false }
  throw "winget list failed for $Id (exit code $(Format-WingetExitCode $code))"
}

# Installs each package winget doesn't list. A failed install, or a UAC prompt that was declined, warns and moves
# on to the next package, so one problem doesn't stop the rest.
function Install-WingetPackages {
  param([Parameter(Mandatory)][AllowEmptyCollection()][pscustomobject[]]$Packages)
  if (-not (Test-WingetAvailable 'installed')) { return }
  foreach ($package in $Packages) {
    if (Test-WingetInstalled $package.Id) {
      Write-Skip "$($package.Id) is already installed"
      continue
    }
    $code = Invoke-NativeCommand 'winget' (@('install', '--id', $package.Id) + $script:QuietArguments + $package.Arguments)
    if ($code -eq 0) {
      Write-Ok "$($package.Id) installed"
    } else {
      Write-Warn "$($package.Id) was not installed (winget exit code $(Format-WingetExitCode $code))"
    }
  }
}

# Upgrades each listed package that's installed. Only these ids, not winget upgrade --all, which would also
# upgrade programs the dotfiles don't manage.
function Update-WingetPackages {
  param([Parameter(Mandatory)][AllowEmptyCollection()][pscustomobject[]]$Packages)
  if (-not (Test-WingetAvailable 'updated')) { return }
  foreach ($package in $Packages) {
    if (-not (Test-WingetInstalled $package.Id)) {
      Write-Skip "$($package.Id) is not installed — skipping"
      continue
    }
    # The install arguments too: an upgrade without --installer-type picks the default installer, and winget
    # refuses one of a different type from the installed version's.
    $code = Invoke-NativeCommand 'winget' (@('upgrade', '--id', $package.Id) + $script:QuietArguments + $package.Arguments)
    if ($code -eq 0) {
      Write-Ok "$($package.Id) updated"
    } elseif ($code -eq $script:NoApplicableUpdate) {
      Write-Skip "$($package.Id) is up to date"
    } else {
      Write-Warn "$($package.Id) was not updated (winget exit code $(Format-WingetExitCode $code))"
    }
  }
}

Export-ModuleMember -Function Test-WingetInstalled, Install-WingetPackages, Update-WingetPackages
