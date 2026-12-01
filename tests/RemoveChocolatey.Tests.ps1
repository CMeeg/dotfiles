Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

BeforeAll {
  # Pester runs top-level code only while discovering tests; these lines apply strictness to the tests themselves.
  Set-StrictMode -Version Latest
  $ErrorActionPreference = 'Stop'

  $script:Script = (Resolve-Path "$PSScriptRoot/../windows/remove-chocolatey.ps1").Path

  function Invoke-Captured {
    param([scriptblock]$Block)
    & $Block 6>&1 | Out-String
  }

  # The calls both fakes logged, in order (they share one log).
  function Get-Calls {
    if (Test-Path -LiteralPath $env:FAKE_CHOCO_LOG) { @(Get-Content -LiteralPath $env:FAKE_CHOCO_LOG) } else { @() }
  }

  function Set-ChocolateyPackages {
    param([string[]]$Names)
    Set-Content -LiteralPath $env:FAKE_CHOCO_STATE -Value @($Names | ForEach-Object { "$_|1.0.0" })
  }
}

Describe 'remove-chocolatey.ps1' -Skip:(-not $IsWindows) {
  BeforeEach {
    $names = 'PATH', 'LOCALAPPDATA', 'USERPROFILE', 'FAKE_CHOCO_STATE', 'FAKE_CHOCO_LOG', 'FAKE_CHOCO_EXIT', 'FAKE_CHOCO_DEPENDS', 'FAKE_WINGET_LOG',
      'FAKE_WINGET_INSTALLED', 'FAKE_WINGET_EXIT'
    $saved = @{}
    foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "remove-chocolatey-test-$([guid]::NewGuid())"
    New-Item -ItemType Directory -Path $tmp | Out-Null
    $env:PATH = "$PSScriptRoot\fakes\windows;$env:PATH"
    $env:FAKE_CHOCO_STATE = "$tmp\choco-state.txt"
    $env:FAKE_CHOCO_LOG = "$tmp\calls.log"
    $env:FAKE_WINGET_LOG = "$tmp\calls.log"
    $env:FAKE_CHOCO_EXIT = $null
    $env:FAKE_CHOCO_DEPENDS = $null
    $env:FAKE_WINGET_INSTALLED = $null
    $env:FAKE_WINGET_EXIT = $null
    $env:LOCALAPPDATA = "$tmp\LocalAppData"
    $env:USERPROFILE = "$tmp\profile"

    # Dot-sourced, its main block doesn't run.
    . $Script

    # Machine and user environment, as the script's wrappers see them.
    $environment = @{
      'Machine|Path' = "C:\Windows;$tmp\chocolatey\bin;C:\Python315"
      'User|Path' = "%USERPROFILE%\.local\bin;$tmp\chocolatey\bin"
      'Machine|ChocolateyInstall' = "$tmp\chocolatey"
      'User|ChocolateyLastPathUpdate' = '134000000000000000'
      'User|ChocolateyToolsLocation' = 'C:\tools'
    }
    Mock Get-StoredVariable { $environment["$Scope|$Name"] }
    Mock Set-StoredVariable { if ([string]::IsNullOrEmpty($Value)) { $environment.Remove("$Scope|$Name") } else { $environment["$Scope|$Name"] = $Value } }
    Mock Test-UvPython { $false }
  }

  AfterEach {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
    Remove-Item -Recurse -Force $tmp
  }

  Context 'packages' {
    It 'previews without -Apply and calls nothing' {
      Set-ChocolateyPackages 'git', 'git.install', 'fnm', 'python312', 'vcredist140'
      $env:FAKE_WINGET_INSTALLED = 'Git.Git'
      $out = Invoke-Captured { Invoke-PackagePlan }
      @(Get-Calls | Where-Object { $_ -notlike 'list *' }) | Should -BeNullOrEmpty
      $out | Should -Match '  ~ choco uninstall git\.install -y -n --skipautouninstaller'
      $out | Should -Match '  ~ winget install --id Schniz\.fnm'
      $out | Should -Match '  ~ choco uninstall python312 -y'
    }

    It 'adopts only when winget sees the program' {
      Set-ChocolateyPackages 'git.install', 'powertoys'
      $env:FAKE_WINGET_INSTALLED = 'Git.Git'
      $out = Invoke-Captured { Invoke-PackagePlan -Apply }
      $calls = Get-Calls
      $calls | Should -Contain 'uninstall git.install -y -n --skipautouninstaller'
      $calls | Where-Object { $_ -like 'uninstall powertoys*' } | Should -BeNullOrEmpty
      $out | Should -Match "  ! powertoys: winget doesn't see Microsoft\.PowerToys"
    }

    It 'replaces a portable package by installing with winget before uninstalling' {
      Set-ChocolateyPackages 'fnm'
      Invoke-Captured { Invoke-PackagePlan -Apply } | Out-Null
      $calls = @(Get-Calls | Where-Object { $_ -notlike 'list *' })
      $calls[0] | Should -BeLike 'install --id Schniz.fnm --exact --source winget*'
      $calls[1] | Should -Be 'uninstall fnm -y'
    }

    It 'keeps a portable package in Chocolatey when the winget install fails' {
      Set-ChocolateyPackages 'pnpm'
      $env:FAKE_WINGET_EXIT = 'install pnpm.pnpm=1'
      $out = Invoke-Captured { Invoke-PackagePlan -Apply }
      Get-Calls | Where-Object { $_ -like 'uninstall pnpm*' } | Should -BeNullOrEmpty
      $out | Should -Match '  ! pnpm: '
    }

    It 'reports a package not in the plan and leaves it' {
      Set-ChocolateyPackages 'someapp'
      $out = Invoke-Captured { Invoke-PackagePlan -Apply }
      Get-Calls | Where-Object { $_ -like 'uninstall *' } | Should -BeNullOrEmpty
      $out | Should -Match "  ! someapp isn't in the plan"
    }

    It 'removes meta packages first and dependencies last' {
      Set-ChocolateyPackages 'vcredist140', 'git.install', 'git', 'chocolatey-core.extension'
      $env:FAKE_WINGET_INSTALLED = 'Git.Git'
      Invoke-Captured { Invoke-PackagePlan -Apply } | Out-Null
      @(Get-Calls | Where-Object { $_ -like 'uninstall *' } | ForEach-Object { ($_ -split ' ')[1] }) |
        Should -Be @('git', 'git.install', 'vcredist140', 'chocolatey-core.extension')
    }

    It 'adopts the newest .NET 10 band and removes the older bands and .NET 8 and 9' {
      Set-ChocolateyPackages 'dotnet-10.0-sdk', 'dotnet-10.0-sdk-3xx', 'dotnet-10.0-sdk-4xx', 'dotnet-10.0-runtime',
        'dotnet-9.0-sdk-2xx', 'dotnet-9.0-desktopruntime', 'dotnet-8.0-runtime'
      $env:FAKE_WINGET_INSTALLED = 'Microsoft.DotNet.SDK.10'
      Invoke-Captured { Invoke-PackagePlan -Apply } | Out-Null
      $calls = Get-Calls
      $calls | Should -Contain 'uninstall dotnet-10.0-sdk-4xx -y -n --skipautouninstaller'
      $calls | Should -Contain 'uninstall dotnet-10.0-sdk-3xx -y'
      $calls | Should -Contain 'uninstall dotnet-10.0-sdk -y -n --skipautouninstaller'
      $calls | Should -Contain 'uninstall dotnet-10.0-runtime -y -n --skipautouninstaller'
      $calls | Should -Contain 'uninstall dotnet-9.0-sdk-2xx -y'
      $calls | Should -Contain 'uninstall dotnet-9.0-desktopruntime -y'
      $calls | Should -Contain 'uninstall dotnet-8.0-runtime -y'
    }

    It "keeps python315 until uv's python is there, unless forced" {
      Set-ChocolateyPackages 'python315'
      $out = Invoke-Captured { Invoke-PackagePlan -Apply }
      Get-Calls | Where-Object { $_ -like 'uninstall python315*' } | Should -BeNullOrEmpty
      $out | Should -Match "  ! python315 stays: uv's python"
      Invoke-Captured { Invoke-PackagePlan -Apply -ForcePython315 } | Out-Null
      Get-Calls | Should -Contain 'uninstall python315 -y'
    }

    It 'keeps jetbrainsmono unless -ForceJetBrainsMono says GitKraken no longer needs it' {
      Set-ChocolateyPackages 'jetbrainsmono'
      $out = Invoke-Captured { Invoke-PackagePlan -Apply }
      Get-Calls | Where-Object { $_ -like 'uninstall jetbrainsmono*' } | Should -BeNullOrEmpty
      $out | Should -Match '  ! jetbrainsmono stays'
      Invoke-Captured { Invoke-PackagePlan -Apply -ForceJetBrainsMono } | Out-Null
      Get-Calls | Should -Contain 'uninstall jetbrainsmono -y'
    }

    It 'tries a refused uninstall again once the package depending on it is gone' {
      # The order the phases give: dotnet-10.0-sdk first, although dotnet-sdk depends on it, which holds up the
      # band below it and the dependencies after that.
      Set-ChocolateyPackages 'dotnet-10.0-sdk', 'dotnet-sdk', 'dotnet-10.0-sdk-4xx', 'vcredist140', 'chocolatey-core.extension'
      $env:FAKE_CHOCO_DEPENDS = 'dotnet-sdk>dotnet-10.0-sdk;dotnet-10.0-sdk>dotnet-10.0-sdk-4xx;dotnet-10.0-sdk-4xx>vcredist140;vcredist140>chocolatey-core.extension'
      $env:FAKE_WINGET_INSTALLED = 'Microsoft.DotNet.SDK.10'
      $out = Invoke-Captured { Invoke-PackagePlan -Apply }
      Get-Content -LiteralPath $env:FAKE_CHOCO_STATE | Should -BeNullOrEmpty
      $out | Should -Match 'Trying the 4 failed uninstalls again \(pass 2\)'
      $out | Should -Not -Match '  ! '
    }

    It 'stops trying again when a pass removes nothing more, and warns once for each package left' {
      Set-ChocolateyPackages 'deno', 'gh', 'vcredist140'
      $env:FAKE_CHOCO_EXIT = 'deno=1'
      $env:FAKE_CHOCO_DEPENDS = 'deno>vcredist140'
      $out = Invoke-Captured { Invoke-PackagePlan -Apply }
      @(Get-Calls | Where-Object { $_ -like 'uninstall deno*' }).Count | Should -Be 2
      Get-Content -LiteralPath $env:FAKE_CHOCO_STATE | ForEach-Object { ($_ -split '\|')[0] } | Should -Be @('deno', 'vcredist140')
      ([regex]::Matches($out, '  ! deno: choco uninstall failed \(exit code 1\)')).Count | Should -Be 1
      ([regex]::Matches($out, '  ! vcredist140: choco uninstall failed \(exit code 1\)')).Count | Should -Be 1
    }

    It 'warns and carries on when an uninstall fails' {
      Set-ChocolateyPackages 'deno', 'gh'
      $env:FAKE_CHOCO_EXIT = 'deno=1'
      $out = Invoke-Captured { Invoke-PackagePlan -Apply }
      $out | Should -Match '  ! deno: choco uninstall failed \(exit code 1\)'
      Get-Calls | Should -Contain 'uninstall gh -y'
    }
  }

  Context 'Chocolatey itself' {
    BeforeEach {
      New-Item -ItemType Directory -Path "$tmp\chocolatey\lib\fnm", "$tmp\chocolatey\bin" | Out-Null
      Set-Content -LiteralPath "$tmp\chocolatey\bin\fnm.exe" -Value 'shim'
    }

    It 'does not remove Chocolatey while packages remain' {
      Set-ChocolateyPackages 'chocolatey', 'someapp'
      $out = Invoke-Captured { Remove-ChocolateyItself -Apply }
      "$tmp\chocolatey" | Should -Exist
      Should -Invoke Set-StoredVariable -Times 0 -Exactly
      $out | Should -Match '  ! Chocolatey still has 1 package'
    }

    It 'backs up before deleting the Chocolatey folder' {
      Set-ChocolateyPackages 'chocolatey'
      Invoke-Captured { Remove-ChocolateyItself -Apply } | Out-Null
      $backup = "$tmp\LocalAppData\chocolatey-removal-backup"
      "$backup\bin\fnm.exe" | Should -Exist
      "$backup\lib\fnm" | Should -Exist
      Get-Content -Raw -LiteralPath "$backup\environment.txt" | Should -Match ([regex]::Escape("$tmp\chocolatey\bin"))
      "$tmp\chocolatey" | Should -Not -Exist
      $environment['Machine|Path'] | Should -Be 'C:\Windows;C:\Python315'
      $environment['User|Path'] | Should -Be '%USERPROFILE%\.local\bin'
      $environment.Keys | Where-Object { $_ -like '*|Chocolatey*' } | Should -BeNullOrEmpty
    }

    It 'previews the removal without changing anything' {
      Set-ChocolateyPackages 'chocolatey'
      $out = Invoke-Captured { Remove-ChocolateyItself }
      "$tmp\chocolatey" | Should -Exist
      "$tmp\LocalAppData\chocolatey-removal-backup" | Should -Not -Exist
      Should -Invoke Set-StoredVariable -Times 0 -Exactly
      $out | Should -Match '  ~ '
    }
  }

  It 'parses in Windows PowerShell 5.1' {
    $check = "`$errors = `$null; [void][Management.Automation.Language.Parser]::ParseFile('$Script', [ref]`$null, [ref]`$errors); `$errors.Count"
    $count = & powershell.exe -NoProfile -Command $check
    "$count".Trim() | Should -Be '0'
  }

  It 'is ASCII only, as Windows PowerShell 5.1 reads a file without a BOM in the ANSI code page' {
    @([IO.File]::ReadAllBytes($Script) | Where-Object { $_ -gt 127 }).Count | Should -Be 0
  }
}
