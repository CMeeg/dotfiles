Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Describe 'Plugin marketplace' {
  BeforeAll {
    # Pester runs top-level code only while discovering tests; these lines apply strictness to the tests themselves.
    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'

    $marketplace = Get-Content -Raw "$PSScriptRoot/../.claude-plugin/marketplace.json" | ConvertFrom-Json
    $folders = @(Get-ChildItem -Directory "$PSScriptRoot/../claude/plugins")
    $manifests = @($folders |
        ForEach-Object { Join-Path $_.FullName '.claude-plugin/plugin.json' } |
        Where-Object { Test-Path $_ })
  }

  It 'is named cmeeg' {
    $marketplace.name | Should -BeExactly 'cmeeg'
  }

  # Claude Code doesn't require a plugin.json, but the version test can only check plugins that have one.
  It 'gives every plugin folder a plugin.json' {
    foreach ($folder in $folders) {
      Join-Path $folder.FullName '.claude-plugin/plugin.json' | Should -Exist -Because $folder.Name
    }
  }

  It 'lists every plugin folder, and only those' {
    $marketplace.plugins.name | Sort-Object | Should -Be ($folders.Name | Sort-Object)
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
