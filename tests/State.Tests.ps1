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
  Import-Module "$PSScriptRoot/../lib/State.psm1" -Force
}

Describe 'State paths' {
  BeforeEach {
    $saved = @{ HOME = $env:HOME; DOTFILES_STATE = $env:DOTFILES_STATE }
    $env:DOTFILES_STATE = '/tmp/state'
  }

  AfterEach {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
  }

  It 'Get-HomeRelativePath matches home in any case on Windows' -Skip:(-not $IsWindows) {
    $env:HOME = 'C:/Users/x'
    Get-AppliedPath 'C:/USERS/X/.gitconfig' | Should -Be '/tmp/state/applied/.gitconfig'
  }

  It 'a target outside home is refused' {
    $env:HOME = '/tmp/h'
    { Get-AppliedPath '/tmp/h2/.gitconfig' } | Should -Throw '*outside the home folder*'
  }
}
