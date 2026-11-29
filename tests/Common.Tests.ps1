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
}

Describe 'Common' {
  BeforeEach {
    $savedHome = $env:HOME
    $savedState = $env:DOTFILES_STATE
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
    New-Item -ItemType Directory -Path $tmp | Out-Null
    Set-DryRun $false
  }

  AfterEach {
    $env:HOME = $savedHome
    $env:DOTFILES_STATE = $savedState
    Set-DryRun $false
    Remove-Item -Recurse -Force $tmp
  }

  It 'Resolve-TargetPath expands a leading tilde from $env:HOME' {
    $env:HOME = '/tmp/h'
    Resolve-TargetPath '~/.bashrc' | Should -Be '/tmp/h/.bashrc'
  }

  It 'Get-StateDir honours DOTFILES_STATE' {
    $env:HOME = '/tmp/h'
    $env:DOTFILES_STATE = '/tmp/state'
    Get-StateDir | Should -Be '/tmp/state'
  }

  It 'Get-StateDir is under ~/.local/state on Linux' -Skip:(-not $IsLinux) {
    $env:HOME = '/tmp/h'
    $env:DOTFILES_STATE = $null
    Get-StateDir | Should -Be '/tmp/h/.local/state/dotfiles'
  }

  It 'Get-StateDir is under LOCALAPPDATA on Windows' -Skip:(-not $IsWindows) {
    $env:DOTFILES_STATE = $null
    $localAppData = [Environment]::GetFolderPath('LocalApplicationData').Replace('\', '/')
    Get-StateDir | Should -Be "$localAppData/dotfiles"
  }

  It 'Get-HomeDir falls back to the user profile folder when HOME is unset' {
    $env:HOME = $null
    Get-HomeDir | Should -Be ([Environment]::GetFolderPath('UserProfile').Replace('\', '/'))
  }

  It 'ConvertTo-SlashPath turns backslashes into forward slashes on Windows' -Skip:(-not $IsWindows) {
    ConvertTo-SlashPath 'C:\Users\x\a' | Should -Be 'C:/Users/x/a'
  }

  It 'ConvertTo-SlashPath keeps a backslash on Linux, where it can be part of a name' -Skip:(-not $IsLinux) {
    ConvertTo-SlashPath '/tmp/a\b' | Should -Be '/tmp/a\b'
  }

  It 'Resolve-TargetPath expands %APPDATA% and returns forward slashes' -Skip:(-not $IsWindows) {
    Resolve-TargetPath '%APPDATA%/herdr/config.toml' | Should -Be "$($env:APPDATA.Replace('\', '/'))/herdr/config.toml"
  }

  It 'Resolve-TargetPath expands @DOCUMENTS@ to the Documents known folder' -Skip:(-not $IsWindows) {
    $documents = [Environment]::GetFolderPath('MyDocuments').Replace('\', '/')
    Resolve-TargetPath '@DOCUMENTS@/PowerShell/profile.ps1' | Should -Be "$documents/PowerShell/profile.ps1"
  }

  It 'Resolve-PhysicalPath keeps a drive-letter path' -Skip:(-not $IsWindows) {
    $windows = $env:SystemRoot.Replace('\', '/')
    Resolve-PhysicalPath $windows | Should -Be $windows
    Resolve-PhysicalPath "$windows/no-such-folder/x" | Should -Be "$windows/no-such-folder/x"
  }

  It 'Test-PathUnder needs the whole folder name' {
    Test-PathUnder '/home/u/.gitconfig' '/home/u' | Should -BeTrue
    Test-PathUnder '/home/u2/.gitconfig' '/home/u' | Should -BeFalse
  }

  It 'Test-PathUnder ignores case on Windows' -Skip:(-not $IsWindows) {
    Test-PathUnder 'C:/USERS/X/.gitconfig' 'C:/Users/x' | Should -BeTrue
  }

  It 'Test-PathUnder is case-sensitive on Linux' -Skip:(-not $IsLinux) {
    Test-PathUnder '/home/U/.gitconfig' '/home/u' | Should -BeFalse
  }

  It 'Invoke-Step prints a dry line and runs nothing in dry-run' {
    Set-DryRun $true
    $out = Invoke-Step "touch $tmp/x" 6>&1 | Out-String
    "$tmp/x" | Should -Not -Exist
    $out | Should -Match '~ touch'
  }

  It 'Invoke-Step fails a pipeline whose first command fails' -Skip:(-not $IsLinux) {
    $out = & {
      try { Invoke-Step 'false | cat' } catch { 'threw' }
    } 6>&1 | Out-String
    $out | Should -Match 'threw'
    $out | Should -Match ([regex]::Escape('Command failed (exit code 1)'))
  }

  It 'Invoke-Step runs a succeeding command' -Skip:(-not $IsLinux) {
    Invoke-Step "touch $tmp/x"
    "$tmp/x" | Should -Exist
  }

  It 'Invoke-Step runs a PowerShell command on Windows' -Skip:(-not $IsWindows) {
    Invoke-Step "Set-Content -LiteralPath '$tmp/x' -Value 'ran'"
    "$tmp/x" | Should -Exist
  }

  It 'Invoke-Step fails with StepFailed when the last native command exits non-zero' -Skip:(-not $IsWindows) {
    $failure = $null
    try { Invoke-Step 'cmd /c exit 3' 6>$null } catch { $failure = $_ }
    $failure.FullyQualifiedErrorId | Should -BeLike 'StepFailed*'
    $failure.Exception.Message | Should -Match ([regex]::Escape('Command failed (exit code 3)'))
  }

  It "Invoke-Step fails with StepFailed when the command isn't found" -Skip:(-not $IsWindows) {
    $failure = $null
    try { Invoke-Step 'no-such-command-for-dotfiles-tests --version' 6>$null } catch { $failure = $_ }
    $failure.FullyQualifiedErrorId | Should -BeLike 'StepFailed*'
    $failure.Exception.Message | Should -Match ([regex]::Escape('Command failed (exit code 1)'))
  }

  It 'Invoke-Step never runs bash on Windows' -Skip:(-not $IsWindows) {
    $savedPath = $env:PATH
    try {
      New-Item -ItemType Directory -Path "$tmp/bin" | Out-Null
      Set-Content -LiteralPath "$tmp/bin/bash.ps1" -Value "Set-Content -LiteralPath '$tmp/bash-ran' -Value 'ran'"
      $env:PATH = "$tmp/bin;$env:PATH"
      Invoke-Step "Set-Content -LiteralPath '$tmp/x' -Value 'ran'"
      "$tmp/x" | Should -Exist
      "$tmp/bash-ran" | Should -Not -Exist
    } finally {
      $env:PATH = $savedPath
    }
  }

  It 'Invoke-NativeCommand returns the exit code without throwing' -Skip:(-not $IsWindows) {
    Invoke-NativeCommand 'cmd' '/c', 'exit 3' | Should -Be 3
  }

  It 'Invoke-NativeCommand prints a dry line, runs nothing and returns 0 in dry-run' {
    Set-DryRun $true
    $out = & { $code = Invoke-NativeCommand 'git' 'init', "$tmp/repo"; "code=$code" } 6>&1 | Out-String
    "$tmp/repo" | Should -Not -Exist
    $out | Should -Match ([regex]::Escape("~ git init $tmp/repo"))
    $out | Should -Match 'code=0'
  }

  It 'Assert-SupportedOs passes on Linux and Windows' {
    { Assert-SupportedOs } | Should -Not -Throw
  }

  It 'Add-PathEntry puts a folder first on PATH once' -Skip:(-not $IsLinux) {
    $savedPath = $env:PATH
    try {
      $env:PATH = '/usr/bin:/bin'
      Add-PathEntry '/tmp/h/.local/bin'
      Add-PathEntry '/tmp/h/.local/bin'
      $env:PATH | Should -Be '/tmp/h/.local/bin:/usr/bin:/bin'
    } finally {
      $env:PATH = $savedPath
    }
  }

  It 'Resolve-PhysicalPath follows links anywhere in the path' -Skip:(-not $IsLinux) {
    New-Item -ItemType Directory -Path "$tmp/real/sub" | Out-Null
    New-Item -ItemType SymbolicLink -Path "$tmp/link" -Target "$tmp/real" | Out-Null
    Resolve-PhysicalPath "$tmp/link/sub/file.txt" | Should -Be "$tmp/real/sub/file.txt"
    Resolve-PhysicalPath "$tmp/link/" | Should -Be "$tmp/real"
    Resolve-PhysicalPath "$tmp/real/missing/x" | Should -Be "$tmp/real/missing/x"
  }

  It "Write-Skip uses the bash scripts' prefix" {
    $out = Write-Skip 'hello' 6>&1 | Out-String
    $out | Should -Match ([regex]::Escape('  - hello'))
  }
}
