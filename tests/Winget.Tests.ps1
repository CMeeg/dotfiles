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
  Import-Module "$PSScriptRoot/../lib/Winget.psm1" -Force
  Import-Module "$PSScriptRoot/../lib/WindowsPackages.psm1" -Force

  function Invoke-Captured {
    param([scriptblock]$Block)
    & $Block 6>&1 | Out-String
  }

  function Get-WingetCalls {
    if (Test-Path -LiteralPath $env:FAKE_WINGET_LOG) { @(Get-Content -LiteralPath $env:FAKE_WINGET_LOG) } else { @() }
  }

  function New-Package {
    param([string]$Id, [string[]]$Arguments = @())
    [pscustomobject]@{ Id = $Id; Arguments = $Arguments }
  }
}

Describe 'winget packages' -Skip:(-not $IsWindows) {
  BeforeEach {
    $saved = @{}
    foreach ($name in 'PATH', 'FAKE_WINGET_LOG', 'FAKE_WINGET_INSTALLED', 'FAKE_WINGET_EXIT') {
      $saved[$name] = [Environment]::GetEnvironmentVariable($name)
    }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "winget-test-$([guid]::NewGuid())"
    New-Item -ItemType Directory -Path $tmp | Out-Null
    $env:PATH = "$PSScriptRoot/fakes/windows;$env:PATH"
    $env:FAKE_WINGET_LOG = "$tmp/calls.log"
    $env:FAKE_WINGET_INSTALLED = $null
    $env:FAKE_WINGET_EXIT = $null
    Set-DryRun $false
  }

  AfterEach {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
    Set-DryRun $false
    Remove-Item -Recurse -Force $tmp
  }

  It 'a .ps1 fake on PATH wins over the real winget.exe' {
    (Get-Command winget).Source | Should -Be (Join-Path "$PSScriptRoot/fakes/windows" 'winget.ps1')
  }

  It "installs only the packages winget doesn't list" {
    $env:FAKE_WINGET_INSTALLED = 'jqlang.jq'
    $out = Invoke-Captured { Install-WingetPackages @((New-Package 'jqlang.jq'), (New-Package 'Schniz.fnm')) }
    $installs = @(Get-WingetCalls | Where-Object { $_ -like 'install *' })
    $installs | Should -Be @('install --id Schniz.fnm --exact --source winget --accept-package-agreements --accept-source-agreements --silent')
    $out | Should -Match '  - jqlang\.jq is already installed'
    $out | Should -Match '  ✓ Schniz\.fnm installed'
  }

  It "passes a package's extra arguments to winget install" {
    $git = @(Get-WindowsPackages | Where-Object Id -eq 'Git.Git')
    $git.Count | Should -Be 1
    Invoke-Captured { Install-WingetPackages $git } | Out-Null
    Get-WingetCalls | Should -Contain 'install --id Git.Git --exact --source winget --accept-package-agreements --accept-source-agreements --silent --custom /COMPONENTS="gitlfs,assoc,assoc_sh"'
  }

  It 'a failed or cancelled install warns with the id and carries on' {
    # 0x8A150011: the installer failed (also what a declined UAC prompt gives).
    $env:FAKE_WINGET_EXIT = "install Git.Git=$(0x8A150011)"
    $out = Invoke-Captured { Install-WingetPackages @((New-Package 'Git.Git'), (New-Package 'jqlang.jq')) }
    $out | Should -Match '  ! Git\.Git was not installed \(winget exit code 0x8A150011\)'
    Get-WingetCalls | Should -Contain 'install --id jqlang.jq --exact --source winget --accept-package-agreements --accept-source-agreements --silent'
    $out | Should -Match '  ✓ jqlang\.jq installed'
  }

  It 'upgrades only listed ids and treats no applicable update as up to date' {
    $env:FAKE_WINGET_INSTALLED = 'Git.Git,jqlang.jq'
    $env:FAKE_WINGET_EXIT = 'upgrade Git.Git=0'
    $out = Invoke-Captured { Update-WingetPackages @((New-Package 'Git.Git'), (New-Package 'jqlang.jq'), (New-Package 'Schniz.fnm')) }
    $upgrades = @(Get-WingetCalls | Where-Object { $_ -like 'upgrade *' })
    $upgrades | Should -Be @(
      'upgrade --id Git.Git --exact --source winget --accept-package-agreements --accept-source-agreements --silent'
      'upgrade --id jqlang.jq --exact --source winget --accept-package-agreements --accept-source-agreements --silent'
    )
    $out | Should -Match '  ✓ Git\.Git updated'
    $out | Should -Match '  - jqlang\.jq is up to date'
    $out | Should -Match '  - Schniz\.fnm is not installed'
    $out | Should -Not -Match '!'
  }

  It "passes a package's install arguments to winget upgrade too" {
    $env:FAKE_WINGET_INSTALLED = 'Microsoft.PowerShell'
    $powershell = @(Get-WindowsPackages | Where-Object Id -eq 'Microsoft.PowerShell')
    $powershell.Count | Should -Be 1
    Invoke-Captured { Update-WingetPackages $powershell } | Out-Null
    Get-WingetCalls | Should -Contain 'upgrade --id Microsoft.PowerShell --exact --source winget --accept-package-agreements --accept-source-agreements --silent --installer-type wix'
  }

  It 'a failed upgrade warns with the id' {
    $env:FAKE_WINGET_INSTALLED = 'Git.Git'
    $env:FAKE_WINGET_EXIT = 'upgrade Git.Git=5'
    $out = Invoke-Captured { Update-WingetPackages @(New-Package 'Git.Git') }
    $out | Should -Match '  ! Git\.Git was not updated \(winget exit code 0x00000005\)'
  }

  It 'Test-WingetInstalled answers from the exit code of winget list' {
    $env:FAKE_WINGET_INSTALLED = 'jqlang.jq'
    Test-WingetInstalled 'jqlang.jq' | Should -BeTrue
    Test-WingetInstalled 'DenoLand.Deno' | Should -BeFalse
    Get-WingetCalls | Should -Contain 'list --id jqlang.jq --exact --source winget --accept-source-agreements'
  }

  It 'Test-WingetInstalled throws on an unexpected exit code' {
    $env:FAKE_WINGET_EXIT = 'list jqlang.jq=7'
    { Test-WingetInstalled 'jqlang.jq' } | Should -Throw '*jqlang.jq*'
  }

  It 'warns and installs or upgrades nothing when winget is missing' {
    Mock Test-Command -ModuleName Winget -ParameterFilter { $Name -eq 'winget' } { $false }
    $out = Invoke-Captured {
      Install-WingetPackages @(New-Package 'Schniz.fnm')
      Update-WingetPackages @(New-Package 'Schniz.fnm')
    }
    Get-WingetCalls | Should -BeNullOrEmpty
    @([regex]::Matches($out, "  ! winget isn't installed")).Count | Should -Be 2
  }

  It '-WhatIf prints the winget commands and runs none' {
    Set-DryRun $true
    $out = Invoke-Captured {
      Install-WingetPackages @(New-Package 'Schniz.fnm')
      Update-WingetPackages @(New-Package 'Schniz.fnm')
    }
    $env:FAKE_WINGET_INSTALLED = 'Schniz.fnm'
    $out += Invoke-Captured { Update-WingetPackages @(New-Package 'Schniz.fnm') }
    @(Get-WingetCalls | Where-Object { $_ -notlike 'list *' }) | Should -BeNullOrEmpty
    $out | Should -Match '  ~ winget install --id Schniz\.fnm --exact'
    $out | Should -Match '  ~ winget upgrade --id Schniz\.fnm --exact'
  }
}

Describe 'Windows package list' {
  It 'lists each id once, with Git, PowerShell and WSL UI installer arguments' {
    $packages = @(Get-WindowsPackages)
    $packages.Id | Group-Object | Where-Object Count -gt 1 | Should -BeNullOrEmpty
    ($packages | Where-Object Id -eq 'Git.Git').Arguments | Should -Be @('--custom', '/COMPONENTS="gitlfs,assoc,assoc_sh"')
    ($packages | Where-Object Id -eq 'Microsoft.PowerShell').Arguments | Should -Be @('--installer-type', 'wix')
    ($packages | Where-Object Id -eq 'OctasoftLtd.WSLUI').Arguments | Should -Be @('--skip-dependencies')
    foreach ($id in 'astral-sh.uv', 'OpenJS.NodeJS.LTS', 'Schniz.fnm', 'pnpm.pnpm', 'jqlang.jq', 'DEVCOM.JetBrainsMonoNerdFont', 'Microsoft.Aspire', 'OctasoftLtd.WSLUI') {
      $packages.Id | Should -Contain $id
    }
    $packages.Id | Where-Object { $_ -like 'Microsoft.DotNet.SDK.*' -or $_ -like 'RubyInstallerTeam.*' } | Should -BeNullOrEmpty
  }
}
