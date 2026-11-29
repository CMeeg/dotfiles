Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot/Common.psm1"

# Retire steps remove tools and files that this repo no longer installs or manages. Each one is idempotent:
# when there's nothing to remove it prints one skip line and changes nothing. They only remove, never install.

# The steps for this OS, in the order they run. Empty until a tool is next removed.
function Get-RetireSteps {
  [OutputType([scriptblock])]
  param()
  [scriptblock[]]$steps = @()
  $steps
}

function Invoke-RetireSteps {
  Write-Status 'Retiring removed tools...'
  foreach ($step in @(Get-RetireSteps)) { & $step }
}

Export-ModuleMember -Function Get-RetireSteps, Invoke-RetireSteps
