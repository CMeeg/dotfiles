Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

BeforeAll {
  # Pester runs top-level code only while discovering tests; these lines apply strictness to the tests themselves.
  Set-StrictMode -Version Latest
  $ErrorActionPreference = 'Stop'

  # Unload the repo's modules first: a module loaded by an earlier test file would stay bound to an older copy of
  # Common (and its dry-run flag) after this file reloads Common with -Force.
  Get-Module Common, Manifest, State, Json, Sync, Retire, Tools, Setup, Winget, WindowsPackages, WindowsEnvironment, WindowsTools,
    WindowsSettings | Remove-Module -Force

  Import-Module "$PSScriptRoot/../lib/Common.psm1" -Force
  Import-Module "$PSScriptRoot/../lib/WindowsSettings.psm1" -Force

  function Invoke-Captured {
    param([scriptblock]$Block)
    & $Block 6>&1 | Out-String
  }

  $script:FileSystem = 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem|LongPathsEnabled'
  $script:DevMode = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock|AllowDevelopmentWithoutDevLicense'
  $script:Hidden = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced|Hidden'
  $script:HideFileExt = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced|HideFileExt'
}

Describe 'Windows setup actions' -Skip:(-not $IsWindows) {
  BeforeEach {
    $savedHome = $env:HOME
    $tmp = (Join-Path ([IO.Path]::GetTempPath()) "windows-settings-test-$([guid]::NewGuid())").Replace('\', '/')
    New-Item -ItemType Directory -Path "$tmp/home" | Out-Null
    $env:HOME = "$tmp/home"
    Set-DryRun $false

    # The registry and the user environment, as the wrappers see them; the mocks below read and write these.
    $registry = @{ $FileSystem = 1; $DevMode = 1; $Hidden = 1; $HideFileExt = 0 }
    $userEnvironment = @{ PROJECTS_DIR = "$tmp\projects" }
    New-Item -ItemType Directory -Path "$tmp/projects" | Out-Null
    New-Item -ItemType Directory -Path "$tmp/home/.ssh" | Out-Null
    Set-Content -LiteralPath "$tmp/home/.ssh/id_ed25519_wsl" -Value 'key'

    Mock Get-RegistryValue -ModuleName WindowsSettings { $registry["$Path|$Name"] }
    Mock Set-RegistryValue -ModuleName WindowsSettings { $registry["$Path|$Name"] = $Value }
    Mock Get-PersistedEnvironmentVariable -ModuleName WindowsSettings { $userEnvironment[$Name] }
    Mock Set-UserEnvironmentVariable -ModuleName WindowsSettings { $userEnvironment[$Name] = $Value }
    Mock Get-WindowsPowerShellPolicy -ModuleName WindowsSettings { 'RemoteSigned' }
    Mock Invoke-Step -ModuleName WindowsSettings {}
    Mock Invoke-Elevated -ModuleName WindowsSettings { $true }
  }

  AfterEach {
    $env:HOME = $savedHome
    Set-DryRun $false
    Remove-Item -Recurse -Force $tmp
  }

  It 'sets nothing and asks for no elevation when every setting is already right' {
    $out = Invoke-Captured { Invoke-WindowsSetupActions }
    Should -Invoke Invoke-Elevated -ModuleName WindowsSettings -Times 0 -Exactly
    Should -Invoke Set-RegistryValue -ModuleName WindowsSettings -Times 0 -Exactly
    Should -Invoke Set-UserEnvironmentVariable -ModuleName WindowsSettings -Times 0 -Exactly
    Should -Invoke Invoke-Step -ModuleName WindowsSettings -Times 0 -Exactly
    $out | Should -Not -Match '  [✓!~] '
  }

  It "sets Windows PowerShell's policy and Explorer's options when they differ" {
    # Restricted until Set-ExecutionPolicy has run, then RemoteSigned when it's read back.
    $script:policyReads = 0
    Mock Get-WindowsPowerShellPolicy -ModuleName WindowsSettings {
      $script:policyReads++
      if ($script:policyReads -eq 1) { 'Restricted' } else { 'RemoteSigned' }
    }
    $registry[$Hidden] = 2
    $registry[$HideFileExt] = 1
    Invoke-Captured { Invoke-WindowsSetupActions } | Out-Null
    Should -Invoke Invoke-Step -ModuleName WindowsSettings -Times 1 -Exactly -ParameterFilter {
      $Command -like 'powershell.exe *Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned*'
    }
    $registry[$Hidden] | Should -Be 1
    $registry[$HideFileExt] | Should -Be 0
  }

  It "ignores Set-ExecutionPolicy's override error and reports the policy it reads back" {
    Mock Get-WindowsPowerShellPolicy -ModuleName WindowsSettings { 'Restricted' }
    $out = Invoke-Captured { Set-WindowsPowerShellPolicy }
    Should -Invoke Invoke-Step -ModuleName WindowsSettings -Times 1 -Exactly -ParameterFilter {
      $Command -like '*catch `[System.Security.SecurityException`]*'
    }
    $out | Should -Match "  ! Windows PowerShell's execution policy is still Restricted"
    $out | Should -Not -Match '✓'
  }

  It "a policy preview hands the command to Invoke-Step, which prints it, and reports no result" {
    Mock Get-WindowsPowerShellPolicy -ModuleName WindowsSettings { 'Restricted' }
    Set-DryRun $true
    Invoke-Captured { Set-WindowsPowerShellPolicy } | Should -Not -Match '  [✓!] '
    Should -Invoke Invoke-Step -ModuleName WindowsSettings -Times 1 -Exactly -ParameterFilter {
      $Command -like '*Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned*'
    }
    Should -Invoke Get-WindowsPowerShellPolicy -ModuleName WindowsSettings -Times 1 -Exactly
  }

  It 'sets long paths and Developer Mode in one elevated call' {
    $registry[$FileSystem] = 0
    $registry.Remove($DevMode)
    Mock Invoke-Elevated -ModuleName WindowsSettings { $registry[$FileSystem] = 1; $registry[$DevMode] = 1; $true }
    $out = Invoke-Captured { Set-AdminSettings }
    Should -Invoke Invoke-Elevated -ModuleName WindowsSettings -Times 1 -Exactly -ParameterFilter {
      $Commands.Count -eq 2 -and ($Commands -join "`n") -match 'LongPathsEnabled' -and ($Commands -join "`n") -match 'AllowDevelopmentWithoutDevLicense'
    }
    $out | Should -Match '  ! Long paths and Developer Mode need administrator rights — Windows will ask once'
    $out | Should -Match '  ✓ Long paths turned on'
    $out | Should -Match '  ✓ Developer Mode turned on'
  }

  It 'warns and carries on when elevation is declined' {
    $registry[$FileSystem] = 0
    $registry[$DevMode] = 0
    Mock Invoke-Elevated -ModuleName WindowsSettings { $false }
    $out = Invoke-Captured { Set-AdminSettings }
    $out | Should -Match '  ! Long paths are still off'
    $out | Should -Match '  ! Developer Mode is still off'
    $out | Should -Not -Match '✓'
  }

  It "reports a setting the elevated call didn't change as still off" {
    $registry[$FileSystem] = 0
    $registry[$DevMode] = 0
    Mock Invoke-Elevated -ModuleName WindowsSettings { $registry[$FileSystem] = 1; $true }
    $out = Invoke-Captured { Set-AdminSettings }
    $out | Should -Match '  ✓ Long paths turned on'
    $out | Should -Match '  ! Developer Mode is still off'
  }

  It 'sets PROJECTS_DIR to the default only when unset and creates that folder' {
    $userEnvironment.Remove('PROJECTS_DIR')
    $out = Invoke-Captured { Set-ProjectsDirectory }
    $expected = "$tmp/home/Projects".Replace('/', '\')
    $userEnvironment['PROJECTS_DIR'] | Should -Be $expected
    $expected | Should -Exist
    $out | Should -Match ([regex]::Escape("PROJECTS_DIR set to $expected"))
  }

  It 'keeps an existing PROJECTS_DIR such as D:\Projects and creates the folder it names' {
    $userEnvironment['PROJECTS_DIR'] = "$tmp\elsewhere\Projects"
    Invoke-Captured { Set-ProjectsDirectory } | Out-Null
    Should -Invoke Set-UserEnvironmentVariable -ModuleName WindowsSettings -Times 0 -Exactly
    "$tmp\elsewhere\Projects" | Should -Exist
  }

  It "warns when the PROJECTS_DIR folder can't be created" {
    # A drive letter that can't exist (Windows assigns letters up to Z).
    $userEnvironment['PROJECTS_DIR'] = '1:\Projects'
    $out = Invoke-Captured { Set-ProjectsDirectory }
    $out | Should -Match "  ! Couldn't create 1:\\Projects"
  }

  It 'creates the WSL key only when it is missing' {
    Invoke-Captured { New-WslSshKey } | Out-Null
    Should -Invoke Invoke-Step -ModuleName WindowsSettings -Times 0 -Exactly
    Remove-Item -LiteralPath "$tmp/home/.ssh/id_ed25519_wsl"
    Invoke-Captured { New-WslSshKey } | Out-Null
    Should -Invoke Invoke-Step -ModuleName WindowsSettings -Times 1 -Exactly -ParameterFilter {
      $Command -like "ssh-keygen -t ed25519 -N '' -C windows-to-wsl-herdr -f *id_ed25519_wsl*"
    }
  }

  It '-WhatIf prints the elevated commands and calls nothing' {
    $registry[$FileSystem] = 0
    $registry[$DevMode] = 0
    $userEnvironment.Remove('PROJECTS_DIR')
    Set-DryRun $true
    $out = Invoke-Captured { Invoke-WindowsSetupActions }
    Should -Invoke Invoke-Elevated -ModuleName WindowsSettings -Times 0 -Exactly
    $out | Should -Match '  ~ .*LongPathsEnabled'
    $out | Should -Match '  ~ .*AllowDevelopmentWithoutDevLicense'
    "$tmp/home/Projects" | Should -Not -Exist
  }
}
