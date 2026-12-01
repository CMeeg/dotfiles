<#
.SYNOPSIS
Moves a machine's programs from Chocolatey to winget, then removes Chocolatey. Previews unless -Apply is given.

.DESCRIPTION
A one-off per machine, kept while the laptops need it. Run it from Windows PowerShell 5.1 as administrator,
after install.ps1 (which installs what's missing, including uv and its Python) and before update.ps1 (which then
upgrades the adopted programs with winget):
powershell -ExecutionPolicy Bypass -File .\windows\remove-chocolatey.ps1
Each Chocolatey package gets one action from the plan below; a package not in it is reported and left alone.
Chocolatey itself goes only once no package is left, after its files, PATH entries and variables are backed up
to %LOCALAPPDATA%\chocolatey-removal-backup.

.PARAMETER Apply
Makes the changes. Without it, the script prints what it would do and changes nothing.

.PARAMETER ForcePython315
Removes Chocolatey's Python 3.15 even though uv's python (~\.local\bin\python.exe) isn't there.

.PARAMETER ForceJetBrainsMono
Removes the plain JetBrains Mono font: pass it once GitKraken uses the JetBrainsMono Nerd Font.
#>
[CmdletBinding()]
param([switch]$Apply, [switch]$ForcePython315, [switch]$ForceJetBrainsMono)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Windows PowerShell 5.1 reads a file without a BOM in the ANSI code page, so this file stays ASCII and writes
# the scripts' symbols as character codes.
$script:Esc = [char]27
$script:Bullet = [char]0x2022
$script:Check = [char]0x2713
$script:Dash = [char]0x2014

function Write-Status { param([string]$Message) Write-Host "$script:Esc[0;36m$script:Bullet $Message$script:Esc[0m" }
function Write-Ok { param([string]$Message) Write-Host "$script:Esc[0;32m  $script:Check $Message$script:Esc[0m" }
function Write-Skip { param([string]$Message) Write-Host "$script:Esc[1;33m  - $Message$script:Esc[0m" }
function Write-Warn { param([string]$Message) Write-Host "$script:Esc[1;33m  ! $Message$script:Esc[0m" }
function Write-Dry { param([string]$Message) Write-Host "$script:Esc[0;34m  ~ $Message$script:Esc[0m" }

# ---------- The plan ----------

#   Adopt   - keep the program and remove only Chocolatey's record of it, once winget sees it under WingetId, so
#             update.ps1's winget step upgrades it from then on.
#   Replace - a portable package, whose files would go with Chocolatey: install WingetId first, then uninstall it.
#   Remove  - uninstall the package and its program.
#   Forget  - remove only the record: meta packages, dependencies and Chocolatey's extensions.
# Phase 1 holds packages that only point at others, phase 3 the dependencies, so each package is uninstalled
# before the ones it depends on.
$script:Plan = @{
  'git' = @{ Action = 'Forget'; Phase = 1 }
  '7zip' = @{ Action = 'Forget'; Phase = 1 }
  'nodejs' = @{ Action = 'Forget'; Phase = 1 }
  'starship' = @{ Action = 'Forget'; Phase = 1 }
  'python' = @{ Action = 'Forget'; Phase = 1 }
  'python3' = @{ Action = 'Forget'; Phase = 1 }
  'ruby' = @{ Action = 'Forget'; Phase = 1 }
  'dotnet' = @{ Action = 'Forget'; Phase = 1 }
  'dotnet-sdk' = @{ Action = 'Forget'; Phase = 1 }
  'dotnet-runtime' = @{ Action = 'Forget'; Phase = 1 }
  'dotnet-desktopruntime' = @{ Action = 'Forget'; Phase = 1 }
  'visualstudio2022-workload-vctools' = @{ Action = 'Forget'; Phase = 1 }
  'git.install' = @{ Action = 'Adopt'; WingetId = 'Git.Git'; Phase = 2 }
  '7zip.install' = @{ Action = 'Adopt'; WingetId = '7zip.7zip'; Phase = 2 }
  'nodejs.install' = @{ Action = 'Adopt'; WingetId = 'OpenJS.NodeJS.LTS'; Phase = 2 }
  'powershell-core' = @{ Action = 'Adopt'; WingetId = 'Microsoft.PowerShell'; Phase = 2 }
  'starship.install' = @{ Action = 'Adopt'; WingetId = 'Starship.Starship'; Phase = 2 }
  'azure-cli' = @{ Action = 'Adopt'; WingetId = 'Microsoft.AzureCLI'; Phase = 2 }
  'azd' = @{ Action = 'Adopt'; WingetId = 'Microsoft.Azd'; Phase = 2 }
  'beyondcompare' = @{ Action = 'Adopt'; WingetId = 'ScooterSoftware.BeyondCompare.5'; Phase = 2 }
  'powertoys' = @{ Action = 'Adopt'; WingetId = 'Microsoft.PowerToys'; Phase = 2 }
  'pgadmin4' = @{ Action = 'Adopt'; WingetId = 'PostgreSQL.pgAdmin'; Phase = 2 }
  'todoist-desktop' = @{ Action = 'Adopt'; WingetId = 'Doist.Todoist'; Phase = 2 }
  'ruby.install' = @{ Action = 'Adopt'; WingetId = 'RubyInstallerTeam.Ruby.3.4'; Phase = 2 }
  'visualstudio2022buildtools' = @{ Action = 'Adopt'; WingetId = 'Microsoft.VisualStudio.2022.BuildTools'; Phase = 2 }
  'fnm' = @{ Action = 'Replace'; WingetId = 'Schniz.fnm'; Phase = 2 }
  'pnpm' = @{ Action = 'Replace'; WingetId = 'pnpm.pnpm'; Phase = 2 }
  'python312' = @{ Action = 'Remove'; Phase = 2 }
  'python313' = @{ Action = 'Remove'; Phase = 2 }
  'python314' = @{ Action = 'Remove'; Phase = 2 }
  'python315' = @{ Action = 'Remove'; Phase = 2; Guard = 'UvPython' }
  'deno' = @{ Action = 'Remove'; Phase = 2 }
  'gh' = @{ Action = 'Remove'; Phase = 2 }
  'jetbrainsmono' = @{ Action = 'Remove'; Phase = 2; Guard = 'Font' }
  'dotnetfx' = @{ Action = 'Forget'; Phase = 3 }
  'visualstudio-installer' = @{ Action = 'Forget'; Phase = 3 }
}

# The step for one package, from the plan or, for families of packages, from its name; $null if it has none.
# The newest .NET 10 SDK band installed is adopted and the older ones removed; .NET 8 and 9 are out of support.
function Get-PackageStep {
  param([string]$Name, [string[]]$Installed)
  if ($script:Plan.ContainsKey($Name)) { return $script:Plan[$Name] }
  if ($Name -match '^dotnet-\d+\.0-sdk$') { return @{ Action = 'Forget'; Phase = 1 } }
  if ($Name -match '^dotnet-(8|9)\.0-(sdk-\dxx|runtime|desktopruntime)$') { return @{ Action = 'Remove'; Phase = 2 } }
  if ($Name -match '^dotnet-10\.0-sdk-(\d)xx$') {
    $newest = @($Installed | Where-Object { $_ -match '^dotnet-10\.0-sdk-\dxx$' } | Sort-Object -Descending)[0]
    if ($Name -eq $newest) { return @{ Action = 'Adopt'; WingetId = 'Microsoft.DotNet.SDK.10'; Phase = 2 } }
    return @{ Action = 'Remove'; Phase = 2 }
  }
  if ($Name -match '^dotnet-10\.0-(runtime|desktopruntime)$') { return @{ Action = 'Forget'; Phase = 3 } }
  if ($Name -match '^(vcredist.*|KB\d+|chocolatey-.+\.extension)$') { return @{ Action = 'Forget'; Phase = 3 } }
  $null
}

# ---------- Lookups and wrappers ----------

# The package names Chocolatey manages, without Chocolatey's own package.
function Get-ChocolateyPackages {
  @(choco list --limit-output | ForEach-Object { ($_ -split '\|')[0] } | Where-Object { $_ -and $_ -ne 'chocolatey' })
}

function Test-WingetSees {
  param([string]$Id)
  winget list --id $Id --exact --source winget --accept-source-agreements *> $null
  $LASTEXITCODE -eq 0
}

# uv's python, which install.ps1 installs. Chocolatey's Pythons come first on the machine PATH while they're
# installed, so this checks the file rather than what 'python' runs.
function Test-UvPython {
  Test-Path -LiteralPath (Join-Path $env:USERPROFILE '.local\bin\python.exe')
}

function Open-EnvironmentKey {
  param([string]$Scope, [bool]$Writable)
  if ($Scope -eq 'Machine') {
    return [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Control\Session Manager\Environment', $Writable)
  }
  [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $Writable)
}

# A machine or user variable as stored, with %VAR% references left unexpanded; $null when it isn't set.
function Get-StoredVariable {
  param([string]$Name, [string]$Scope)
  $key = Open-EnvironmentKey $Scope $false
  try { $key.GetValue($Name, $null, 'DoNotExpandEnvironmentNames') } finally { $key.Close() }
}

# Sets a machine or user variable, keeping its registry kind, or removes it when $Value is empty. Programs
# already running keep their copy; a new sign-in picks up the change.
function Set-StoredVariable {
  param([string]$Name, [AllowNull()][AllowEmptyString()][string]$Value, [string]$Scope)
  $key = Open-EnvironmentKey $Scope $true
  try {
    if ([string]::IsNullOrEmpty($Value)) {
      $key.DeleteValue($Name, $false)
    } else {
      $kind = if ($key.GetValueNames() -contains $Name) { $key.GetValueKind($Name) } else { 'String' }
      $key.SetValue($Name, $Value, $kind)
    }
  } finally {
    $key.Close()
  }
}

# Runs a native command and returns its exit code, or in a preview only prints it and returns 0.
function Invoke-Native {
  param([string]$Command, [string[]]$Arguments, [switch]$Apply)
  if (-not $Apply) {
    Write-Dry "$Command $($Arguments -join ' ')"
    return 0
  }
  & $Command @Arguments | Out-Host
  $LASTEXITCODE
}

# ---------- Packages ----------

# Returns choco's exit code; the caller decides whether a failure is final.
function Invoke-Uninstall {
  param([string]$Name, [switch]$RecordOnly, [switch]$Apply)
  $arguments = @('uninstall', $Name, '-y')
  if ($RecordOnly) { $arguments += '-n', '--skipautouninstaller' }
  Invoke-Native 'choco' $arguments -Apply:$Apply
}

# Runs one package's step. Returns 0 when it's done or deliberately kept, or choco's exit code when the uninstall
# failed, which may only mean another package still depends on this one.
function Invoke-PackageStep {
  param([string]$Name, [hashtable]$Step, [switch]$Apply, [switch]$ForcePython315, [switch]$ForceJetBrainsMono)
  if ($Step.ContainsKey('Guard')) {
    if ($Step.Guard -eq 'UvPython' -and -not $ForcePython315 -and -not (Test-UvPython)) {
      Write-Warn "$Name stays: uv's python (~\.local\bin\python.exe) isn't there yet $script:Dash run install.ps1 first, or pass -ForcePython315"
      return 0
    }
    if ($Step.Guard -eq 'Font' -and -not $ForceJetBrainsMono) {
      Write-Warn "$Name stays: pass -ForceJetBrainsMono once GitKraken uses the JetBrainsMono Nerd Font"
      return 0
    }
  }
  switch ($Step.Action) {
    'Adopt' {
      if (-not (Test-WingetSees $Step.WingetId)) {
        Write-Warn "${Name}: winget doesn't see $($Step.WingetId), so it stays in Chocolatey"
        return 0
      }
      $code = Invoke-Uninstall $Name -RecordOnly -Apply:$Apply
      if ($code -eq 0 -and $Apply) { Write-Ok "${Name}: Chocolatey's record removed; the program stays, and winget upgrades it as $($Step.WingetId)" }
      return $code
    }
    'Replace' {
      if (-not (Test-WingetSees $Step.WingetId)) {
        $code = Invoke-Native 'winget' @('install', '--id', $Step.WingetId, '--exact', '--source', 'winget',
          '--accept-package-agreements', '--accept-source-agreements', '--silent') -Apply:$Apply
        if ($code -ne 0) {
          Write-Warn "${Name}: winget couldn't install $($Step.WingetId) (exit code $code), so it stays in Chocolatey"
          return 0
        }
      }
      $code = Invoke-Uninstall $Name -Apply:$Apply
      if ($code -eq 0 -and $Apply) { Write-Ok "${Name}: replaced by winget's $($Step.WingetId)" }
      return $code
    }
    'Remove' {
      $code = Invoke-Uninstall $Name -Apply:$Apply
      if ($code -eq 0 -and $Apply) { Write-Ok "${Name}: uninstalled" }
      return $code
    }
    'Forget' {
      $code = Invoke-Uninstall $Name -RecordOnly -Apply:$Apply
      if ($code -eq 0 -and $Apply) { Write-Ok "${Name}: Chocolatey's record removed" }
      return $code
    }
  }
  0
}

function Invoke-PackagePlan {
  param([switch]$Apply, [switch]$ForcePython315, [switch]$ForceJetBrainsMono)
  $installed = @(Get-ChocolateyPackages)
  Write-Status "Chocolatey packages ($($installed.Count))..."
  $index = 0
  $steps = foreach ($name in $installed) {
    $index++
    $step = Get-PackageStep $name $installed
    if (-not $step) {
      Write-Warn "$name isn't in the plan $script:Dash left alone"
      continue
    }
    [pscustomobject]@{ Name = $name; Step = $step; Index = $index }
  }
  # Windows PowerShell's Sort-Object isn't stable, so the list's own order breaks ties within a phase.
  $pending = @($steps | Sort-Object { $_.Step.Phase }, Index)
  # The phases don't capture every dependency, and choco refuses to uninstall a package another installed package
  # depends on, so the failed steps are tried again while a pass still makes progress.
  $pass = 1
  $failed = @()
  while ($pending.Count) {
    $failed = @(foreach ($item in $pending) {
        $code = Invoke-PackageStep $item.Name $item.Step -Apply:$Apply -ForcePython315:$ForcePython315 -ForceJetBrainsMono:$ForceJetBrainsMono
        if ($code -ne 0) { $item | Add-Member -NotePropertyName Code -NotePropertyValue $code -Force -PassThru }
      })
    if (-not $failed.Count -or $failed.Count -eq $pending.Count) { break }
    $pass++
    Write-Status "Trying the $($failed.Count) failed uninstalls again (pass $pass), now that other packages are gone..."
    $pending = $failed
  }
  foreach ($item in $failed) { Write-Warn "$($item.Name): choco uninstall failed (exit code $($item.Code))" }
}

# ---------- Chocolatey itself ----------

function Remove-ChocolateyItself {
  param([switch]$Apply)
  Write-Status 'Chocolatey itself...'
  $left = @(Get-ChocolateyPackages)
  if ($left.Count) {
    if ($Apply) {
      $packages = if ($left.Count -eq 1) { 'package' } else { 'packages' }
      Write-Warn "Chocolatey still has $($left.Count) $packages ($($left -join ', ')) $script:Dash not removing it"
      return
    }
    Write-Skip 'Once no package is left:'
  }
  $root = Get-StoredVariable 'ChocolateyInstall' 'Machine'
  if (-not $root) { $root = Join-Path $env:ProgramData 'chocolatey' }
  $bin = Join-Path $root 'bin'
  $backup = Join-Path $env:LOCALAPPDATA 'chocolatey-removal-backup'
  $variables = 'ChocolateyInstall', 'ChocolateyToolsLocation', 'ChocolateyLastPathUpdate'
  if (-not $Apply) {
    Write-Dry "Back up $root\lib, $root\bin, the machine and user PATH and the Chocolatey variables to $backup"
    Write-Dry "Remove $bin from the machine and user PATH"
    Write-Dry "Remove the machine and user variables $($variables -join ', ')"
    Write-Dry "Delete $root"
    return
  }

  New-Item -ItemType Directory -Path $backup -Force | Out-Null
  foreach ($folder in 'lib', 'bin') {
    $source = Join-Path $root $folder
    if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination $backup -Recurse -Force }
  }
  $saved = foreach ($scope in 'Machine', 'User') {
    foreach ($name in @('Path') + $variables) { "$scope $name=$(Get-StoredVariable $name $scope)" }
  }
  Set-Content -LiteralPath (Join-Path $backup 'environment.txt') -Value $saved

  foreach ($scope in 'Machine', 'User') {
    $path = Get-StoredVariable 'Path' $scope
    if (-not $path) { continue }
    $entries = @($path -split ';')
    $kept = @($entries | Where-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') -ine $bin.TrimEnd('\') })
    if ($kept.Count -ne $entries.Count) { Set-StoredVariable 'Path' ($kept -join ';') $scope }
    foreach ($name in $variables) {
      if ($null -ne (Get-StoredVariable $name $scope)) { Set-StoredVariable $name $null $scope }
    }
  }
  if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
  Write-Ok "Chocolatey removed $script:Dash its lib, bin, PATH entries and variables are backed up in $backup"
}

# ---------- Main ----------

function Invoke-Main {
  $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
  if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Warn 'Run this from Windows PowerShell as administrator: Chocolatey and the programs it installed are all-users'
    exit 1
  }
  if (-not (Get-Command choco -ErrorAction SilentlyContinue)) {
    Write-Skip "Chocolatey isn't installed $script:Dash nothing to do"
    exit 0
  }
  if (-not $Apply) { Write-Host "$script:Esc[0;34mPreview $script:Dash nothing changes; run again with -Apply to make these changes$script:Esc[0m" }
  Invoke-PackagePlan -Apply:$Apply -ForcePython315:$ForcePython315 -ForceJetBrainsMono:$ForceJetBrainsMono
  Remove-ChocolateyItself -Apply:$Apply
  # Any package still in Chocolatey (a failed uninstall, a failed winget install or a guard that held) means
  # Chocolatey stayed, so the run didn't finish.
  if ($Apply -and @(Get-ChocolateyPackages).Count) { exit 1 }
}

# Dot-sourced (as the tests do), the script only defines its functions.
if ($MyInvocation.InvocationName -ne '.') { Invoke-Main }
