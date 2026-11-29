Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

BeforeAll {
  # Pester runs top-level code only while discovering tests; these lines apply strictness to the tests themselves.
  Set-StrictMode -Version Latest
  $ErrorActionPreference = 'Stop'

  Get-Module Common, Manifest, State, Json, Sync, Retire, Tools, Setup | Remove-Module -Force
  Import-Module "$PSScriptRoot/TestHelpers.psm1" -Force
}

Describe 'install.ps1 on Windows' -Skip:(-not $IsWindows) {
  BeforeEach {
    # A fixture home, repo and state, so the dry run's sync reads nothing of this machine's.
    $f = New-SyncFixture
  }

  AfterEach {
    Remove-SyncFixture
  }

  It 'install.ps1 -WhatIf runs on Windows and prints no apt, sudo, sshd or linger lines' {
    $output = & pwsh -NoProfile -File "$PSScriptRoot/../install.ps1" -WhatIf 2>&1 | Out-String
    $LASTEXITCODE | Should -Be 0 -Because $output
    $output | Should -Match 'Retiring removed tools'
    $output | Should -Match 'Syncing dotfiles'
    $output | Should -Match 'Running setup actions'
    $output | Should -Not -Match 'apt|sudo|sshd|linger'
  }
}
