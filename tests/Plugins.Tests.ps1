Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Describe 'Plugin marketplace' {
  BeforeAll {
    # Pester runs top-level code only while discovering tests; these lines apply strictness to the tests themselves.
    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'

    $marketplace = Get-Content -Raw "$PSScriptRoot/../.claude-plugin/marketplace.json" | ConvertFrom-Json
    $manifests = @(Get-ChildItem -Directory "$PSScriptRoot/../claude/plugins" |
        ForEach-Object { Join-Path $_.FullName '.claude-plugin/plugin.json' } |
        Where-Object { Test-Path $_ })
  }

  It 'is named cmeeg' {
    $marketplace.name | Should -BeExactly 'cmeeg'
  }

  It 'lists every plugin folder, and only those' {
    $folders = $manifests | ForEach-Object { Split-Path (Split-Path (Split-Path $_)) -Leaf } | Sort-Object
    $marketplace.plugins.name | Sort-Object | Should -Be $folders
    foreach ($plugin in $marketplace.plugins) {
      $plugin.source | Should -BeExactly "./claude/plugins/$($plugin.name)"
    }
  }

  # A version in either pins people using the marketplace to a cached copy until it's bumped.
  It 'gives no plugin a version' {
    foreach ($manifest in $manifests) {
      $json = Get-Content -Raw $manifest | ConvertFrom-Json
      $json.PSObject.Properties.Name | Should -Not -Contain 'version' -Because $manifest
    }
    foreach ($plugin in $marketplace.plugins) {
      $plugin.PSObject.Properties.Name | Should -Not -Contain 'version' -Because $plugin.name
    }
  }
}
