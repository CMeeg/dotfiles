Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot/Common.psm1"
Import-Module "$PSScriptRoot/WindowsEnvironment.psm1"

# Windows settings as setup actions, run after sync by install.ps1 and update.ps1. Each checks the current value
# first, so a machine that's already set up changes nothing and asks for no administrator rights.

$script:Explorer = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'

# The settings that need administrator rights: one registry value each, on when it's 1.
$script:AdminSettings = @(
  [pscustomobject]@{
    Label = 'Long paths'; Verb = 'are'; Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem'; Name = 'LongPathsEnabled'
  }
  [pscustomobject]@{
    Label = 'Developer Mode'; Verb = 'is'; Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
    Name = 'AllowDevelopmentWithoutDevLicense'
  }
)

# Runs PowerShell commands in one elevated child process, so Windows asks for administrator rights once. Its
# output can't be seen here, so callers read back what they set. False when the prompt is declined or the
# commands fail.
function Invoke-Elevated {
  [OutputType([bool])]
  param([Parameter(Mandatory)][string[]]$Commands)
  # Encoded, so no quoting is lost on the way through Start-Process.
  $script = "`$ErrorActionPreference = 'Stop'; " + ($Commands -join '; ')
  $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($script))
  try {
    $process = Start-Process pwsh -Verb RunAs -Wait -PassThru -ArgumentList "-NoProfile -EncodedCommand $encoded"
  } catch {
    # A declined UAC prompt
    return $false
  }
  $process.ExitCode -eq 0
}

# Windows PowerShell's own policy, which PowerShell 7's doesn't share.
function Get-WindowsPowerShellPolicy {
  [OutputType([string])]
  param()
  $PSNativeCommandUseErrorActionPreference = $false
  "$(powershell.exe -NoProfile -Command 'Get-ExecutionPolicy -Scope CurrentUser' 2>$null)".Trim()
}

# RemoteSigned, so Windows PowerShell runs local scripts (its profile, bootstrap.ps1) but not unsigned downloaded ones.
function Set-WindowsPowerShellPolicy {
  if ((Get-WindowsPowerShellPolicy) -eq 'RemoteSigned') {
    Write-Skip "Windows PowerShell's execution policy is already RemoteSigned"
    return
  }
  # A process-scope policy, such as the Bypass that bootstrap.ps1 is run with and its child processes inherit,
  # makes Set-ExecutionPolicy save the setting and then report it as overridden, so that error is ignored and
  # the setting is read back instead.
  Invoke-Step ("powershell.exe -NoProfile -Command 'try { Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned " +
    "-Force -ErrorAction Stop } catch [System.Security.SecurityException] { }'")
  if (Test-DryRun) { return }
  $policy = Get-WindowsPowerShellPolicy
  if ($policy -eq 'RemoteSigned') {
    Write-Ok "Windows PowerShell's execution policy set to RemoteSigned"
  } else {
    Write-Warn "Windows PowerShell's execution policy is still $policy — set it with: Set-ExecutionPolicy -Scope CurrentUser RemoteSigned"
  }
}

function Set-ExplorerOptions {
  $wanted = @{ Hidden = 1; HideFileExt = 0 }
  $changed = $false
  foreach ($name in 'Hidden', 'HideFileExt') {
    if ((Get-RegistryValue $script:Explorer $name) -ne $wanted[$name]) {
      Set-RegistryValue $script:Explorer $name $wanted[$name]
      $changed = $true
    }
  }
  if ($changed) {
    Write-Ok 'Explorer shows hidden files and file extensions (in windows opened from now on)'
  } else {
    Write-Skip 'Explorer already shows hidden files and file extensions'
  }
}

# PROJECTS_DIR names the machine's projects folder (Windows Terminal starts there). Set by hand where a machine
# differs; otherwise it's the user profile's Projects folder, stored expanded in Windows form.
function Set-ProjectsDirectory {
  $dir = Get-PersistedEnvironmentVariable 'PROJECTS_DIR' 'User'
  if ($dir) {
    Write-Skip "PROJECTS_DIR is already set ($dir)"
  } else {
    $dir = "$(Get-HomeDir)/Projects".Replace('/', '\')
    Set-UserEnvironmentVariable 'PROJECTS_DIR' $dir
    Write-Ok "PROJECTS_DIR set to $dir — set it yourself on a machine that keeps projects elsewhere; sign out and in (or end every WindowsTerminal.exe) before opening Terminal"
  }
  if (Test-Path -LiteralPath $dir) { return }
  if (Test-DryRun) {
    Write-Dry "Create $dir"
    return
  }
  try {
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
  } catch {
    Write-Warn "Couldn't create $dir ($($_.Exception.Message)) — check PROJECTS_DIR"
    return
  }
  Write-Ok "Created $dir"
}

# Long paths and Developer Mode need administrator rights. Only the ones still off are set, together, so Windows
# asks once; a declined prompt isn't a failure, and each value is read again afterwards to report what's set.
function Set-AdminSettings {
  $off = @($script:AdminSettings | Where-Object { (Get-RegistryValue $_.Path $_.Name) -ne 1 })
  if (-not $off.Count) {
    Write-Skip 'Long paths and Developer Mode are already on'
    return
  }
  $commands = @($off | ForEach-Object {
      "if (-not (Test-Path '$($_.Path)')) { New-Item -Path '$($_.Path)' -Force | Out-Null }; " +
      "New-ItemProperty -Path '$($_.Path)' -Name '$($_.Name)' -Value 1 -PropertyType DWord -Force | Out-Null"
    })
  $labels = ($off.Label -join ' and ')
  if (Test-DryRun) {
    foreach ($command in $commands) { Write-Dry "As administrator: $command" }
    return
  }
  $need = if ($off.Count -gt 1 -or $off[0].Verb -eq 'are') { 'need' } else { 'needs' }
  Write-Warn "$labels $need administrator rights — Windows will ask once"
  [void](Invoke-Elevated $commands)
  foreach ($setting in $off) {
    if ((Get-RegistryValue $setting.Path $setting.Name) -eq 1) {
      Write-Ok "$($setting.Label) turned on"
    } else {
      Write-Warn "$($setting.Label) $($setting.Verb) still off — run ./install.ps1 again and accept the administrator prompt"
    }
  }
}

# The Herdr app reaches WSL over SSH with a key of its own. It has no passphrase, as the app's background
# reconnects can't type one; the key only opens the localhost-only sshd in WSL (see windows/README.md).
function New-WslSshKey {
  $key = "$(Get-HomeDir)/.ssh/id_ed25519_wsl"
  if (Test-Path -LiteralPath $key) {
    Write-Skip 'The SSH key for WSL (~/.ssh/id_ed25519_wsl) already exists'
    return
  }
  Invoke-Step "ssh-keygen -t ed25519 -N '' -C windows-to-wsl-herdr -f '$key'"
  Write-Ok 'Created ~/.ssh/id_ed25519_wsl — add its .pub to ~/.ssh/authorized_keys in WSL (see windows/README.md)'
}

function Invoke-WindowsSetupActions {
  Set-WindowsPowerShellPolicy
  Set-ExplorerOptions
  Set-ProjectsDirectory
  Set-AdminSettings
  New-WslSshKey
}

Export-ModuleMember -Function Invoke-Elevated, Get-WindowsPowerShellPolicy, Set-WindowsPowerShellPolicy, Set-ExplorerOptions,
  Set-ProjectsDirectory, Set-AdminSettings, New-WslSshKey, Invoke-WindowsSetupActions
