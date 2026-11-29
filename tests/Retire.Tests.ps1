Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

BeforeAll {
  # Pester runs top-level code only while discovering tests; these lines apply strictness to the tests themselves.
  Set-StrictMode -Version Latest
  $ErrorActionPreference = 'Stop'

  # Unload the repo's modules first: a module loaded by an earlier test file would stay bound to an older copy of
  # Common (and its dry-run flag) after this file reloads Common with -Force.
  Get-Module Common, Manifest, State, Json, Sync, Retire, Tools, Setup | Remove-Module -Force

  Import-Module "$PSScriptRoot/../lib/Common.psm1" -Force
  Import-Module "$PSScriptRoot/../lib/Retire.psm1" -Force

  function Invoke-Captured {
    param([scriptblock]$Block)
    & $Block 6>&1 | Out-String
  }
}

Describe 'retire steps' {
  BeforeEach {
    $saved = @{ HOME = $env:HOME; DOTFILES_STATE = $env:DOTFILES_STATE }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "retire-test-$([guid]::NewGuid())"
    New-Item -ItemType Directory -Path "$tmp/home" | Out-Null
    $env:HOME = "$tmp/home"
    $env:DOTFILES_STATE = "$tmp/state"
    Set-DryRun $false
  }

  AfterEach {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
    Set-DryRun $false
    Remove-Item -Recurse -Force $tmp
  }

  It 'Invoke-RetireSteps prints its heading and runs no step on Linux' -Skip:(-not $IsLinux) {
    $out = Invoke-Captured { Invoke-RetireSteps }
    $out.Trim() | Should -BeExactly '• Retiring removed tools...'
  }
}

Describe 'retire steps on Windows' -Skip:(-not $IsWindows) {
  BeforeEach {
    $saved = @{}
    foreach ($name in 'HOME', 'PATH', 'FAKE_WINGET_LOG', 'FAKE_WINGET_INSTALLED') { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
    $tmp = (Join-Path ([IO.Path]::GetTempPath()) "retire-test-$([guid]::NewGuid())").Replace('\', '/')
    $h = "$tmp/home"
    $aspireBin = "$h/.aspire/bin"
    New-Item -ItemType Directory -Path $h | Out-Null
    $env:HOME = $h
    $env:PATH = "$PSScriptRoot/fakes/windows;$env:PATH"
    $env:FAKE_WINGET_LOG = "$tmp/winget.log"
    $env:FAKE_WINGET_INSTALLED = $null
    Set-DryRun $false

    # The user environment as the wrappers see it; the user Path is kept as stored, %VAR% entries unexpanded.
    $userEnvironment = @{}
    $userPath = @{ Value = "C:\keep;$($aspireBin.Replace('/', '\'));%SystemRoot%\tools" }
    Mock Get-PersistedEnvironmentVariable -ModuleName Retire { $userEnvironment[$Name] }
    Mock Set-UserEnvironmentVariable -ModuleName Retire { $userEnvironment.Remove($Name) }
    Mock Get-UserPath -ModuleName Retire { $userPath.Value }
    Mock Set-UserPath -ModuleName Retire { $userPath.Value = $Value }
  }

  AfterEach {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
    Set-DryRun $false
    Remove-Item -Recurse -Force $tmp
  }

  It "removes the Aspire script install and its PATH entry once winget's Aspire is installed" {
    New-Item -ItemType Directory -Path $aspireBin | Out-Null
    Set-Content -LiteralPath "$aspireBin/aspire.exe" -Value 'exe'
    $env:FAKE_WINGET_INSTALLED = 'Microsoft.Aspire'
    $out = Invoke-Captured { Invoke-RetireAspireScriptInstall }
    $aspireBin | Should -Not -Exist
    $userPath.Value | Should -BeExactly 'C:\keep;%SystemRoot%\tools'
    $out | Should -Match '  ✓ '
  }

  It "keeps the Aspire script install while winget's Aspire is missing" {
    New-Item -ItemType Directory -Path $aspireBin | Out-Null
    $out = Invoke-Captured { Invoke-RetireAspireScriptInstall }
    $aspireBin | Should -Exist
    Should -Invoke Set-UserPath -ModuleName Retire -Times 0 -Exactly
    $out | Should -Match "  - Aspire's script install stays until winget's Aspire is installed"
  }

  It 'removes the herdr installer variables with NullString, not an empty string' {
    $userEnvironment['HC_INSTALLING'] = '1'
    $userEnvironment['HERDR_INSTALLING'] = '1'
    Invoke-Captured { Invoke-RetireHerdrInstallerVariables } | Out-Null
    # The wrapper turns an empty value into [NullString]::Value, which removes the variable (see WindowsEnvironment).
    foreach ($variable in 'HC_INSTALLING', 'HERDR_INSTALLING') {
      Should -Invoke Set-UserEnvironmentVariable -ModuleName Retire -Times 1 -Exactly -ParameterFilter {
        $Name -eq $variable -and [string]::IsNullOrEmpty($Value)
      }
    }
  }

  It 'prints one skip line per step when there is nothing to remove' {
    $out = Invoke-Captured { Invoke-RetireSteps }
    $lines = @($out -split "`r?`n" | Where-Object { $_.Trim() })
    $lines[0] | Should -Match 'Retiring removed tools'
    @($lines | Select-Object -Skip 1) | ForEach-Object { $_ | Should -Match '^  - ' }
    $lines.Count | Should -Be 3
  }

  It '-WhatIf removes nothing' {
    New-Item -ItemType Directory -Path $aspireBin | Out-Null
    $env:FAKE_WINGET_INSTALLED = 'Microsoft.Aspire'
    $userEnvironment['HC_INSTALLING'] = '1'
    Set-DryRun $true
    $out = Invoke-Captured { Invoke-RetireSteps }
    $aspireBin | Should -Exist
    Should -Invoke Set-UserPath -ModuleName Retire -Times 0 -Exactly
    Should -Invoke Set-UserEnvironmentVariable -ModuleName Retire -Times 0 -Exactly
    $out | Should -Match '  ~ .*\.aspire'
    $out | Should -Match '  ~ .*HC_INSTALLING'
  }
}
