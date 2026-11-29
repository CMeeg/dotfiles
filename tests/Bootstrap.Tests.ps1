Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

BeforeAll {
  # Pester runs top-level code only while discovering tests; these lines apply strictness to the tests themselves.
  Set-StrictMode -Version Latest
  $ErrorActionPreference = 'Stop'

  $script:Bootstrap = (Resolve-Path "$PSScriptRoot/../bootstrap.ps1").Path
}

Describe 'bootstrap.ps1' -Skip:(-not $IsWindows) {
  BeforeEach {
    $saved = @{}
    foreach ($name in 'PATH', 'FAKE_PWSH_LOG', 'FAKE_PWSH_EXIT') { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "bootstrap-test-$([guid]::NewGuid())"
    New-Item -ItemType Directory -Path $tmp | Out-Null
    $env:FAKE_PWSH_LOG = "$tmp\pwsh.log"
    $env:FAKE_PWSH_EXIT = '0'
  }

  AfterEach {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
    Remove-Item -Recurse -Force $tmp
  }

  It 'parses in Windows PowerShell 5.1' {
    $check = "`$errors = `$null; [void][Management.Automation.Language.Parser]::ParseFile('$Bootstrap', [ref]`$null, [ref]`$errors); `$errors.Count"
    $count = & powershell.exe -NoProfile -Command $check
    $LASTEXITCODE | Should -Be 0
    "$count".Trim() | Should -Be '0'
  }

  It 'is ASCII only, as Windows PowerShell 5.1 reads a file without a BOM in the ANSI code page' {
    $bytes = [IO.File]::ReadAllBytes($Bootstrap)
    @($bytes | Where-Object { $_ -gt 127 }).Count | Should -Be 0
  }

  It 'runs install.ps1 with the arguments when pwsh exists, and exits with its exit code' {
    $env:PATH = "$PSScriptRoot\fakes\bootstrap;$env:PATH"
    $env:FAKE_PWSH_EXIT = '3'
    $output = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $Bootstrap -WhatIf -SkipRetire 2>&1 | Out-String
    $LASTEXITCODE | Should -Be 3 -Because $output
    $install = Join-Path (Split-Path $Bootstrap) 'install.ps1'
    # Windows PowerShell quotes an argument only when it has spaces.
    (Get-Content -LiteralPath $env:FAKE_PWSH_LOG).Trim() |
      Should -Match "^-NoProfile -File `"?$([regex]::Escape($install))`"? -WhatIf -SkipRetire$"
  }
}
