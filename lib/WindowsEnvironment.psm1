Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot/Common.psm1"

# The registry and the persisted (user and machine) environment, behind small functions that tests replace with
# Pester's Mock, so no test reads or writes the real ones.

# A value under a registry key, or $null when the key or value is missing.
function Get-RegistryValue {
  param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Name)
  $item = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue
  if ($item) { $item.$Name }
}

# Sets a DWORD value, creating the key if needed. Does nothing in dry-run but print what it would set.
function Set-RegistryValue {
  param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][int]$Value)
  if (Test-DryRun) {
    Write-Dry "Set $Path\$Name to $Value"
    return
  }
  if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
  New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType DWord -Force | Out-Null
}

# A variable as stored for the user or the machine (what a new process starts with), not this process's copy.
function Get-PersistedEnvironmentVariable {
  param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][ValidateSet('User', 'Machine')][string]$Scope)
  [Environment]::GetEnvironmentVariable($Name, $Scope)
}

# An empty value removes the variable. PowerShell passes $null to a .NET string parameter as '', which sets the
# registry value to an empty string rather than removing it, so removal passes [NullString]::Value.
function Set-EnvironmentVariableIn {
  param([string]$Name, $Value, [EnvironmentVariableTarget]$Target)
  if ([string]::IsNullOrEmpty($Value)) {
    [Environment]::SetEnvironmentVariable($Name, [NullString]::Value, $Target)
  } else {
    [Environment]::SetEnvironmentVariable($Name, [string]$Value, $Target)
  }
}

# Sets a user environment variable, or removes it when $Value is $null or empty. Does nothing in dry-run but
# print what it would do.
function Set-UserEnvironmentVariable {
  param([Parameter(Mandatory)][string]$Name, [AllowNull()][AllowEmptyString()][string]$Value)
  if (Test-DryRun) {
    if ([string]::IsNullOrEmpty($Value)) { Write-Dry "Remove the user variable $Name" } else { Write-Dry "Set the user variable $Name to $Value" }
    return
  }
  Set-EnvironmentVariableIn $Name $Value 'User'
}

# The user's Path as stored, with %VAR% entries unexpanded (Get-PersistedEnvironmentVariable expands them), or
# $null when the user has none.
function Get-UserPath {
  [OutputType([string])]
  param()
  $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
  if (-not $key) { return $null }
  try { $key.GetValue('Path', $null, 'DoNotExpandEnvironmentNames') } finally { $key.Dispose() }
}

# Writes the user's Path back with its registry kind kept, so %VAR% entries stay variables (.NET would write a
# plain string). Running programs keep their copy; a new sign-in picks up the change. Does nothing in dry-run but
# print what it would do.
function Set-UserPath {
  param([Parameter(Mandatory)][AllowEmptyString()][string]$Value)
  if (Test-DryRun) {
    Write-Dry "Set the user Path to $Value"
    return
  }
  $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
  try {
    $kind = if ($key.GetValueNames() -contains 'Path') { $key.GetValueKind('Path') } else { 'ExpandString' }
    $key.SetValue('Path', $Value, $kind)
  } finally {
    $key.Dispose()
  }
}

# Rebuilds this process's PATH from the machine and user PATH, as a new terminal would get it, so tools an
# installer just put on PATH are found without opening one. Folders only this process has (put first by the
# scripts or by tests) stay first.
function Update-ProcessPath {
  $persisted = foreach ($scope in 'Machine', 'User') {
    $value = Get-PersistedEnvironmentVariable 'Path' $scope
    if ($value) { $value -split ';' | Where-Object { $_ } | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_) } }
  }
  $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
  foreach ($dir in $persisted) { [void]$seen.Add($dir.TrimEnd('\')) }
  $processOnly = @($env:PATH -split ';' | Where-Object { $_ -and -not $seen.Contains($_.TrimEnd('\')) })

  $entries = [Collections.Generic.List[string]]::new()
  $added = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
  foreach ($dir in @($processOnly) + @($persisted)) {
    if ($added.Add($dir.TrimEnd('\'))) { $entries.Add($dir) }
  }
  $env:PATH = $entries -join ';'
}

Export-ModuleMember -Function Get-RegistryValue, Set-RegistryValue, Get-PersistedEnvironmentVariable, Set-UserEnvironmentVariable,
  Get-UserPath, Set-UserPath, Update-ProcessPath
