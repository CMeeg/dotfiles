<#
.SYNOPSIS
Installs PowerShell 7 with winget if it's missing, then runs install.ps1 with the same arguments.

.DESCRIPTION
For a fresh Windows machine, which has Windows PowerShell 5.1 but not PowerShell 7:
powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1
With -WhatIf it still installs PowerShell 7, as the preview needs it to run, and says so.

.PARAMETER SkipRetire
Passed on to install.ps1: skips the retire steps.
#>
[CmdletBinding(SupportsShouldProcess)]
param([switch]$SkipRetire)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Windows PowerShell 5.1 reads a file without a BOM in the ANSI code page, so this file stays ASCII and writes
# the scripts' symbols as character codes. It has no `e escape either.
$esc = [char]27
$bullet = [char]0x2022
$check = [char]0x2713
$dash = [char]0x2014

function Write-Status { param([string]$Message) Write-Host "$esc[0;36m$bullet $Message$esc[0m" }
function Write-Ok { param([string]$Message) Write-Host "$esc[0;32m  $check $Message$esc[0m" }
function Write-Warn { param([string]$Message) Write-Host "$esc[1;33m  ! $Message$esc[0m" }

# PATH first, then the MSIX's app execution alias, then where an MSI install puts it: this process's PATH
# predates an install made a moment ago.
function Find-Pwsh {
  $command = Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($command) { return $command.Source }
  foreach ($installed in (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe'), (Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe')) {
    if (Test-Path -LiteralPath $installed) { return $installed }
  }
  $null
}

$pwsh = Find-Pwsh
if (-not $pwsh) {
  Write-Status 'Installing PowerShell 7 with winget...'
  if ($WhatIfPreference) { Write-Warn "-WhatIf still installs PowerShell 7 $dash the preview runs in it" }
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Warn "winget isn't installed $dash install App Installer from the Microsoft Store, then run this script again"
    exit 1
  }
  winget install --id Microsoft.PowerShell --exact --source winget --accept-package-agreements --accept-source-agreements
  if ($LASTEXITCODE -ne 0) {
    Write-Warn "winget couldn't install PowerShell 7 (exit code $LASTEXITCODE)"
    exit 1
  }
  $pwsh = Find-Pwsh
  if (-not $pwsh) {
    Write-Warn "PowerShell 7 was installed but pwsh.exe wasn't found $dash open a new terminal and run this script again"
    exit 1
  }
  Write-Ok 'PowerShell 7 installed'
}

$arguments = @()
if ($WhatIfPreference) { $arguments += '-WhatIf' }
if ($SkipRetire) { $arguments += '-SkipRetire' }
& $pwsh -NoProfile -File (Join-Path $PSScriptRoot 'install.ps1') @arguments
exit $LASTEXITCODE
