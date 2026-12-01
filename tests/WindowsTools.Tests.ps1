Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

BeforeAll {
  # Pester runs top-level code only while discovering tests; these lines apply strictness to the tests themselves.
  Set-StrictMode -Version Latest
  $ErrorActionPreference = 'Stop'

  # Unload the repo's modules first: a module loaded by an earlier test file would stay bound to an older copy of
  # Common (and its dry-run flag) after this file reloads Common with -Force.
  Get-Module Common, Manifest, State, Json, Sync, Retire, Tools, Setup, Winget, WindowsPackages, WindowsEnvironment, WindowsTools |
    Remove-Module -Force

  Import-Module "$PSScriptRoot/../lib/Common.psm1" -Force
  Import-Module "$PSScriptRoot/../lib/WindowsTools.psm1" -Force

  function Invoke-Captured {
    param([scriptblock]$Block)
    & $Block 6>&1 | Out-String
  }

  function Get-Calls {
    param([string]$Log)
    if (Test-Path -LiteralPath $Log) { @(Get-Content -LiteralPath $Log) } else { @() }
  }
}

Describe 'Windows tools' -Skip:(-not $IsWindows) {
  BeforeEach {
    $names = 'PATH', 'DOTFILES_REPO', 'FAKE_TOOLS_LOG', 'FAKE_WINGET_LOG', 'FAKE_WINGET_INSTALLED', 'FAKE_WINGET_EXIT',
      'FAKE_WINGET_SEARCH', 'FAKE_DOTNET_OUTPUT', 'FAKE_FNM_OUTPUT', 'FAKE_CODE_OUTPUT'
    $saved = @{}
    foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
    foreach ($name in $names | Where-Object { $_ -like 'FAKE_*' }) { [Environment]::SetEnvironmentVariable($name, $null) }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "windows-tools-test-$([guid]::NewGuid())"
    New-Item -ItemType Directory -Path $tmp | Out-Null
    $env:PATH = "$PSScriptRoot/fakes/windows;$env:PATH"
    $env:FAKE_TOOLS_LOG = "$tmp/tools.log"
    $env:FAKE_WINGET_LOG = "$tmp/winget.log"
    Set-DryRun $false
  }

  AfterEach {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
    Set-DryRun $false
    Remove-Item -Recurse -Force $tmp
  }

  Context '.NET' {
    It 'Get-SupportedDotnetMajors returns the active channels' {
      Mock Invoke-RestMethod -ModuleName WindowsTools {
        '{"releases-index":[{"channel-version":"11.0","support-phase":"active"},{"channel-version":"10.0","support-phase":"active"},{"channel-version":"9.0","support-phase":"eol"}]}' |
          ConvertFrom-Json
      }
      Get-SupportedDotnetMajors | Should -Be @(11, 10)
    }

    It 'Get-SupportedDotnetMajors falls back to the newest installed SDK when the lookup fails' {
      Mock Invoke-RestMethod -ModuleName WindowsTools { throw 'offline' }
      $env:FAKE_DOTNET_OUTPUT = "9.0.300 [C:\Program Files\dotnet\sdk]`n10.0.100 [C:\Program Files\dotnet\sdk]"
      $result = @(Get-SupportedDotnetMajors 6>&1)
      @($result | Where-Object { $_ -is [int] }) | Should -Be @(10)
      ($result | Out-String) | Should -Match "  ! Couldn't read \.NET's release index"
    }

    It 'Install-DotnetSdks installs each supported major with winget' {
      Mock Invoke-RestMethod -ModuleName WindowsTools {
        '{"releases-index":[{"channel-version":"11.0","support-phase":"active"},{"channel-version":"10.0","support-phase":"active"}]}' | ConvertFrom-Json
      }
      $env:FAKE_WINGET_INSTALLED = 'Microsoft.DotNet.SDK.10'
      Invoke-Captured { Install-DotnetSdks } | Out-Null
      @(Get-Calls $env:FAKE_WINGET_LOG | Where-Object { $_ -like 'install *' }) |
        Should -Be @('install --id Microsoft.DotNet.SDK.11 --exact --source winget --accept-package-agreements --accept-source-agreements --silent')
    }
  }

  Context 'updates in a dry run' {
    It 'Update-DotnetSdks installs a new major and upgrades only the ones already there' {
      Mock Invoke-RestMethod -ModuleName WindowsTools {
        '{"releases-index":[{"channel-version":"11.0","support-phase":"active"},{"channel-version":"10.0","support-phase":"active"}]}' | ConvertFrom-Json
      }
      $env:FAKE_WINGET_INSTALLED = 'Microsoft.DotNet.SDK.10'
      Set-DryRun $true
      $out = Invoke-Captured { Update-DotnetSdks }
      $out | Should -Match '  ~ winget install --id Microsoft\.DotNet\.SDK\.11 '
      $out | Should -Match '  ~ winget upgrade --id Microsoft\.DotNet\.SDK\.10 '
      $out | Should -Not -Match 'SDK\.11 is not installed'
      $out | Should -Not -Match 'winget upgrade --id Microsoft\.DotNet\.SDK\.11 '
    }

    It 'Update-Ruby installs a new line without then calling it not installed' {
      $env:FAKE_WINGET_SEARCH = 'Ruby 4.0.2-1-x64     RubyInstallerTeam.Ruby.4.0        4.0.2-1'
      Set-DryRun $true
      $out = Invoke-Captured { Update-Ruby }
      $out | Should -Match '  ~ winget install --id RubyInstallerTeam\.Ruby\.4\.0 '
      $out | Should -Not -Match 'is not installed'
    }
  }

  Context 'Ruby' {
    BeforeEach {
      $env:FAKE_WINGET_SEARCH = @(
        'Name                 Id                                Version'
        '---------------------------------------------------------------'
        'Ruby 3.4.9-1-x64     RubyInstallerTeam.Ruby.3.4        3.4.9-1'
        'Ruby 4.0.2-1-x64     RubyInstallerTeam.Ruby.4.0        4.0.2-1'
        'Ruby 3.10.0-1-x64    RubyInstallerTeam.Ruby.3.10       3.10.0-1'
        'Ruby+Devkit 4.1.0    RubyInstallerTeam.RubyWithDevKit.4.1 4.1.0-1'
      ) -join "`n"
    }

    It 'Get-LatestRubyId picks the newest line' {
      $env:FAKE_WINGET_SEARCH = ($env:FAKE_WINGET_SEARCH -split "`n" | Where-Object { $_ -notmatch '3\.10' }) -join "`n"
      Get-LatestRubyId | Should -Be 'RubyInstallerTeam.Ruby.4.0'
    }

    It 'Get-LatestRubyId compares versions as numbers, not text' {
      $env:FAKE_WINGET_SEARCH = ($env:FAKE_WINGET_SEARCH -split "`n" | Where-Object { $_ -notmatch '4\.0' }) -join "`n"
      Get-LatestRubyId | Should -Be 'RubyInstallerTeam.Ruby.3.10'
    }

    It 'Update-Ruby installs a newer line and leaves the old one with a hint' {
      $env:FAKE_WINGET_SEARCH = ($env:FAKE_WINGET_SEARCH -split "`n" | Where-Object { $_ -notmatch '3\.10' }) -join "`n"
      $env:FAKE_WINGET_INSTALLED = 'RubyInstallerTeam.Ruby.3.4'
      $out = Invoke-Captured { Update-Ruby }
      $calls = Get-Calls $env:FAKE_WINGET_LOG
      $calls | Should -Contain 'install --id RubyInstallerTeam.Ruby.4.0 --exact --source winget --accept-package-agreements --accept-source-agreements --silent'
      $calls | Where-Object { $_ -like 'uninstall *' } | Should -BeNullOrEmpty
      $out | Should -Match '  ! Ruby 3\.4 is still installed — uninstall it with winget when nothing needs it'
    }
  }

  Context 'fnm' {
    It 'Set-FnmDefaultSystem skips when system is already the default' {
      $env:FAKE_FNM_OUTPUT = "* v24.16.0`n* system default"
      $out = Invoke-Captured { Set-FnmDefaultSystem }
      Get-Calls $env:FAKE_TOOLS_LOG | Should -Not -Contain 'fnm default system'
      $out | Should -Match '  - '
    }

    It 'Set-FnmDefaultSystem makes the system Node the default' {
      $env:FAKE_FNM_OUTPUT = "* v24.16.0 default`n* system"
      Invoke-Captured { Set-FnmDefaultSystem } | Out-Null
      Get-Calls $env:FAKE_TOOLS_LOG | Should -Contain 'fnm default system'
    }
  }

  Context 'VS Code' {
    It 'Install-VsCodeExtensions installs only missing extensions' {
      $env:DOTFILES_REPO = "$tmp/repo"
      New-Item -ItemType Directory -Path "$tmp/repo/vscode" | Out-Null
      Set-Content -LiteralPath "$tmp/repo/vscode/extensions.txt" -Value "a.one`nb.two`n`nc.three"
      $env:FAKE_CODE_OUTPUT = "A.One`nc.three"
      Invoke-Captured { Install-VsCodeExtensions } | Out-Null
      Get-Calls $env:FAKE_TOOLS_LOG | Should -Contain 'code --install-extension b.two'
      @(Get-Calls $env:FAKE_TOOLS_LOG | Where-Object { $_ -like '*--install-extension*' }).Count | Should -Be 1
    }
  }

  Context 'Python' {
    BeforeEach {
      New-Item -ItemType Directory -Path "$tmp/Microsoft/WindowsApps", "$tmp/.local/bin", "$tmp/empty" | Out-Null
      Set-Content -LiteralPath "$tmp/Microsoft/WindowsApps/python.exe" -Value ''
      Set-Content -LiteralPath "$tmp/.local/bin/python.exe" -Value ''
    }

    It "Test-PythonStoreAlias is true when the saved user PATH reaches the WindowsApps alias first, whatever this process's PATH says" {
      Mock Get-PersistedEnvironmentVariable -ModuleName WindowsTools -ParameterFilter { $Scope -eq 'Machine' } { "$tmp\empty" }
      Mock Get-PersistedEnvironmentVariable -ModuleName WindowsTools -ParameterFilter { $Scope -eq 'User' } {
        "$tmp\Microsoft\WindowsApps;$tmp\.local\bin"
      }
      $env:PATH = "$tmp\.local\bin;$env:PATH"
      Test-PythonStoreAlias | Should -BeTrue
    }

    It "Test-PythonStoreAlias is false when the saved PATH reaches uv's python first" {
      Mock Get-PersistedEnvironmentVariable -ModuleName WindowsTools -ParameterFilter { $Scope -eq 'Machine' } { $null }
      Mock Get-PersistedEnvironmentVariable -ModuleName WindowsTools -ParameterFilter { $Scope -eq 'User' } {
        "$tmp\.local\bin\;$tmp\Microsoft\WindowsApps"
      }
      Test-PythonStoreAlias | Should -BeFalse
    }

    It 'Test-PythonStoreAlias is false when no saved PATH entry has a python.exe' {
      Mock Get-PersistedEnvironmentVariable -ModuleName WindowsTools { "$tmp\empty" }
      Test-PythonStoreAlias | Should -BeFalse
    }
  }

  Context 'installers' {
    It 'Install-ClaudeCodeWindows, Install-HerdrWindows and Install-HerdrApp skip what is installed' {
      Mock Test-Path -ModuleName WindowsTools -ParameterFilter { $LiteralPath -like '*herdr-app.exe' } { $true }
      Set-DryRun $true
      $out = Invoke-Captured { Install-ClaudeCodeWindows; Install-HerdrWindows; Install-HerdrApp }
      $out | Should -Not -Match '  ~ '
      @([regex]::Matches($out, '  - .* is already installed')).Count | Should -Be 3
    }
  }
}
