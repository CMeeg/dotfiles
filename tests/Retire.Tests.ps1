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
