Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

BeforeAll {
  # Pester runs top-level code only while discovering tests; these lines apply strictness to the tests themselves.
  Set-StrictMode -Version Latest
  $ErrorActionPreference = 'Stop'

  # Unload the repo's modules first: a module loaded by an earlier test file would stay bound to an older copy of
  # Common (and its dry-run flag) after this file reloads Common with -Force.
  Get-Module Common, Manifest, State, Json, Sync, Retire, Tools, Setup, Winget, WindowsPackages, WindowsEnvironment |
    Remove-Module -Force

  Import-Module "$PSScriptRoot/../lib/Common.psm1" -Force
  Import-Module "$PSScriptRoot/../lib/WindowsEnvironment.psm1" -Force
}

Describe 'Windows environment' -Skip:(-not $IsWindows) {
  BeforeEach {
    $savedPath = $env:PATH
    Set-DryRun $false
  }

  AfterEach {
    $env:PATH = $savedPath
    $env:DOTFILES_TEST_VARIABLE = $null
    Set-DryRun $false
  }

  It 'Update-ProcessPath adds a folder winget put on the user PATH' {
    Mock Get-PersistedEnvironmentVariable -ModuleName WindowsEnvironment -ParameterFilter { $Scope -eq 'Machine' } { 'C:\Windows;C:\Program Files\Git\cmd' }
    Mock Get-PersistedEnvironmentVariable -ModuleName WindowsEnvironment -ParameterFilter { $Scope -eq 'User' } { 'C:\Users\x\AppData\Local\Microsoft\WinGet\Links' }
    $env:PATH = 'C:\fakes;C:\Windows;C:\Program Files\Git\cmd'
    Update-ProcessPath
    $env:PATH | Should -Be 'C:\fakes;C:\Windows;C:\Program Files\Git\cmd;C:\Users\x\AppData\Local\Microsoft\WinGet\Links'
  }

  It "Update-ProcessPath doesn't repeat a folder that differs only by case or a trailing slash" {
    Mock Get-PersistedEnvironmentVariable -ModuleName WindowsEnvironment -ParameterFilter { $Scope -eq 'Machine' } { 'C:\Windows\' }
    Mock Get-PersistedEnvironmentVariable -ModuleName WindowsEnvironment -ParameterFilter { $Scope -eq 'User' } { $null }
    $env:PATH = 'c:\windows'
    Update-ProcessPath
    @($env:PATH -split ';').Count | Should -Be 1
  }

  It 'Set-UserEnvironmentVariable removes a variable when given $null' {
    # The process scope stands in for the user's: the same code path, without touching the real user environment.
    InModuleScope WindowsEnvironment {
      Set-EnvironmentVariableIn 'DOTFILES_TEST_VARIABLE' 'set' 'Process'
      $env:DOTFILES_TEST_VARIABLE | Should -Be 'set'
      Set-EnvironmentVariableIn 'DOTFILES_TEST_VARIABLE' $null 'Process'
      Test-Path Env:DOTFILES_TEST_VARIABLE | Should -BeFalse
    }
  }

  It 'Set-UserEnvironmentVariable, Set-RegistryValue and Set-UserPath change nothing in dry-run' {
    Set-DryRun $true
    $out = & {
      Set-UserEnvironmentVariable 'DOTFILES_TEST_VARIABLE' 'x'
      Set-RegistryValue 'HKCU:\Software\DotfilesTest' 'Value' 1
    } 6>&1 | Out-String
    $out | Should -Match '  ~ Set the user variable DOTFILES_TEST_VARIABLE'
    $out | Should -Match ([regex]::Escape('  ~ Set HKCU:\Software\DotfilesTest\Value to 1'))

    $before = Get-UserPath
    $out = Set-UserPath 'C:\dotfiles-test' 6>&1 | Out-String
    $out | Should -Match ([regex]::Escape('  ~ Set the user Path to C:\dotfiles-test'))
    Get-UserPath | Should -BeExactly $before
    Test-Path 'HKCU:\Software\DotfilesTest' | Should -BeFalse
  }
}
