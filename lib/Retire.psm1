Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot/Common.psm1"
Import-Module "$PSScriptRoot/Winget.psm1"
Import-Module "$PSScriptRoot/WindowsEnvironment.psm1"

# Retire steps remove tools and files that this repo no longer installs or manages. Each one is idempotent:
# when there's nothing to remove it prints one skip line and changes nothing. They only remove, never install.

# Aspire comes from winget on Windows, so the copy its install script put in ~/.aspire/bin goes, with its user
# Path entry. Only once winget's Aspire is installed: retire runs before the tools, so a machine's first install
# keeps the script copy and its next update removes it.
function Invoke-RetireAspireScriptInstall {
  $bin = "$(Get-HomeDir)/.aspire/bin"
  if (-not (Test-Path -LiteralPath $bin)) {
    Write-Skip "Aspire's script install is not present"
    return
  }
  if (-not (Test-WingetInstalled 'Microsoft.Aspire')) {
    Write-Skip "Aspire's script install stays until winget's Aspire is installed"
    return
  }
  $windowsBin = $bin.Replace('/', '\')
  $userPath = Get-UserPath
  $entries = @(if ($userPath) { $userPath -split ';' })
  $kept = @($entries | Where-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') -ine $windowsBin })
  if (Test-DryRun) {
    Write-Dry "Delete $windowsBin"
    if ($kept.Count -ne $entries.Count) { Write-Dry "Remove $windowsBin from the user Path" }
    return
  }
  Remove-Item -LiteralPath $bin -Recurse -Force
  if ($kept.Count -ne $entries.Count) { Set-UserPath ($kept -join ';') }
  Write-Ok "Aspire's script install removed ($windowsBin and its user Path entry) — winget's Aspire replaces it"
}

# herdr's Windows installers leave these set in the user environment after they finish.
function Invoke-RetireHerdrInstallerVariables {
  $set = @('HC_INSTALLING', 'HERDR_INSTALLING' | Where-Object { Get-PersistedEnvironmentVariable $_ 'User' })
  if (-not $set.Count) {
    Write-Skip "herdr's installers left no variables behind"
    return
  }
  foreach ($name in $set) {
    if (Test-DryRun) {
      Write-Dry "Remove the user variable $name"
    } else {
      Set-UserEnvironmentVariable $name $null
    }
  }
  Write-Ok "Removed the user variables herdr's installers leave behind: $($set -join ', ')"
}

# The steps for this OS, in the order they run. Linux has none until a tool is next removed.
function Get-RetireSteps {
  [OutputType([scriptblock])]
  param()
  [scriptblock[]]$steps = @()
  if ($IsWindows) {
    $steps = { Invoke-RetireAspireScriptInstall }, { Invoke-RetireHerdrInstallerVariables }
  }
  $steps
}

function Invoke-RetireSteps {
  Write-Status 'Retiring removed tools...'
  foreach ($step in @(Get-RetireSteps)) { & $step }
}

Export-ModuleMember -Function Get-RetireSteps, Invoke-RetireSteps, Invoke-RetireAspireScriptInstall, Invoke-RetireHerdrInstallerVariables
