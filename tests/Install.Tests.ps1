Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

BeforeAll {
  # Pester runs top-level code only while discovering tests; these lines apply strictness to the tests themselves.
  Set-StrictMode -Version Latest
  $ErrorActionPreference = 'Stop'

  Get-Module Common, Manifest, State, Json, Sync, Retire, Tools, Setup | Remove-Module -Force
  Import-Module "$PSScriptRoot/TestHelpers.psm1" -Force
}

Describe 'install.ps1 and update.ps1 on Linux' -Skip:(-not $IsLinux) {
  BeforeEach {
    # A fixture home, repo and state, and a PATH of system folders and fakes, so the dry runs find none of this
    # machine's own tools and make no network requests (curl's fake fails, as an offline lookup would).
    $f = New-SyncFixture
    $savedPath = $env:PATH
    $bin = "$($f.Root)/bin"
    foreach ($name in 'curl', 'uv', 'pnpm') {
      Write-FixtureFile "$bin/$name" "#!/usr/bin/env bash`nexit 1`n"
      chmod +x "$bin/$name"
    }
    $pwshDir = Split-Path (Get-Command pwsh).Source
    $env:PATH = "${bin}:${pwshDir}:/usr/sbin:/usr/bin:/sbin:/bin"
  }

  AfterEach {
    $env:PATH = $savedPath
    Remove-SyncFixture
  }

  It 'install.ps1 -WhatIf installs uv and pnpm with their PATH edits turned off' {
    Remove-Item "$bin/uv", "$bin/pnpm"
    $output = & pwsh -NoProfile -File "$PSScriptRoot/../install.ps1" -WhatIf 2>&1 | Out-String
    $LASTEXITCODE | Should -Be 0 -Because $output
    $output | Should -Match ([regex]::Escape('~ curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh'))
    $output | Should -Match ([regex]::Escape('~ uv python install --default --preview-features python-install-default'))
    $output | Should -Match ([regex]::Escape('~ curl -fsSL https://get.pnpm.io/install.sh | env PNPM_NO_MODIFY_PATH=1 sh -'))
  }

  It 'update.ps1 -WhatIf runs uv self update, uv python upgrade and pnpm self-update' {
    $output = & pwsh -NoProfile -File "$PSScriptRoot/../update.ps1" -WhatIf 2>&1 | Out-String
    $LASTEXITCODE | Should -Be 0 -Because $output
    $output | Should -Match '~ uv self update'
    $output | Should -Match '~ uv python install --default --preview-features python-install-default'
    $output | Should -Match '~ uv python upgrade'
    $output | Should -Match '~ pnpm self-update'
  }
}

Describe 'install.ps1 on Windows' -Skip:(-not $IsWindows) {
  BeforeEach {
    # A fixture home, repo and state, so the dry run's sync reads nothing of this machine's, and a fake winget.
    # LOCALAPPDATA too: the scripts put the tool folders under it ahead of PATH, which would put this machine's
    # real herdr and winget-linked tools ahead of the fakes.
    $f = New-SyncFixture
    $saved = @{ PATH = $env:PATH; LOCALAPPDATA = $env:LOCALAPPDATA; FAKE_WINGET_LOG = $env:FAKE_WINGET_LOG; FAKE_WINGET_INSTALLED = $env:FAKE_WINGET_INSTALLED }
    $env:LOCALAPPDATA = "$($f.Root)\LocalAppData"
    $env:PATH = "$PSScriptRoot/fakes/windows;$env:PATH"
    $env:FAKE_WINGET_LOG = "$($f.Root)/winget.log"
    $env:FAKE_WINGET_INSTALLED = 'Git.Git'
    Write-FixtureFile "$($f.Repo)/vscode/extensions.txt" "ms-vscode-remote.remote-wsl`n"
  }

  AfterEach {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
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

  It 'install.ps1 -WhatIf lists the winget packages as installed or to install, and installs none' {
    $output = & pwsh -NoProfile -File "$PSScriptRoot/../install.ps1" -WhatIf 2>&1 | Out-String
    $LASTEXITCODE | Should -Be 0 -Because $output
    $output | Should -Match '  - Git\.Git is already installed'
    $output | Should -Match '  ~ winget install --id jqlang\.jq --exact'
    @(Get-Content -LiteralPath $env:FAKE_WINGET_LOG | Where-Object { $_ -like 'install *' -or $_ -like 'upgrade *' }) |
      Should -BeNullOrEmpty
  }

  It 'update.ps1 -WhatIf on Windows upgrades the packages and WSL, and changes nothing' {
    $output = & pwsh -NoProfile -File "$PSScriptRoot/../update.ps1" -WhatIf 2>&1 | Out-String
    $LASTEXITCODE | Should -Be 0 -Because $output
    $output | Should -Match '  ~ winget upgrade --id Git\.Git --exact'
    $output | Should -Match '  ~ wsl --update'
    $output | Should -Not -Match 'apt|sudo'
    @(Get-Content -LiteralPath $env:FAKE_WINGET_LOG | Where-Object { $_ -like 'install *' -or $_ -like 'upgrade *' }) |
      Should -BeNullOrEmpty
  }
}
