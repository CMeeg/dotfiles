Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot/Common.psm1"
Import-Module "$PSScriptRoot/Tools.psm1"
Import-Module "$PSScriptRoot/Winget.psm1"
Import-Module "$PSScriptRoot/WindowsEnvironment.psm1"

# Windows tools that need more than a fixed winget id: the .NET SDKs and Ruby (whose ids carry a version),
# settings for fnm and VS Code, and the tools with installers of their own.

function New-WingetPackage {
  param([string]$Id)
  [pscustomobject]@{ Id = $Id; Arguments = @() }
}

# ---------- .NET ----------

# .NET's own index of release channels, with each one's support phase.
$script:DotnetReleasesIndex = 'https://dotnetcli.blob.core.windows.net/dotnet/release-metadata/releases-index.json'

# The major versions of the installed SDKs, newest first ("10.0.100 [C:\Program Files\dotnet\sdk]" → 10).
function Get-InstalledDotnetMajors {
  [OutputType([int[]])]
  param()
  if (-not (Test-Command dotnet)) { return }
  $PSNativeCommandUseErrorActionPreference = $false
  @(dotnet --list-sdks 2>$null) | ForEach-Object { if ($_ -match '^(\d+)\.') { [int]$Matches[1] } } |
    Sort-Object -Unique -Descending
}

# The .NET major versions in active support, newest first. A read-only lookup, so it runs in dry-run too. When
# the index can't be read, it warns and falls back to the newest SDK already installed.
function Get-SupportedDotnetMajors {
  [OutputType([int[]])]
  param()
  try {
    $index = Invoke-RestMethod -Uri $script:DotnetReleasesIndex -TimeoutSec 20
    $majors = @($index.'releases-index' | Where-Object { $_.'support-phase' -eq 'active' } |
        ForEach-Object { [int]($_.'channel-version' -split '\.')[0] } | Sort-Object -Unique -Descending)
    if (-not $majors.Count) { throw 'it lists no channel in active support' }
    return $majors
  } catch {
    $installed = @(Get-InstalledDotnetMajors)
    if ($installed.Count) {
      Write-Warn "Couldn't read .NET's release index ($($_.Exception.Message)), so the newest installed SDK, .NET $($installed[0]), stands in for the supported ones"
      return $installed[0]
    }
    Write-Warn "Couldn't read .NET's release index ($($_.Exception.Message)), and no .NET SDK is installed — skipping .NET"
  }
}

function Get-DotnetSdkPackages {
  param([int[]]$Majors)
  foreach ($major in $Majors) { New-WingetPackage "Microsoft.DotNet.SDK.$major" }
}

# Installs the SDK of each .NET major in support. One that goes out of support stays installed.
function Install-DotnetSdks {
  Write-Status 'Installing the supported .NET SDKs...'
  Install-WingetPackages @(Get-DotnetSdkPackages @(Get-SupportedDotnetMajors))
}

# Installs a newly supported major and upgrades the SDKs already installed. Each package is either installed or
# upgraded, so a dry run doesn't follow "installed" with "not installed".
function Update-DotnetSdks {
  Write-Status 'Updating the .NET SDKs...'
  $supported = @(Get-SupportedDotnetMajors)
  $new = @($supported | Where-Object { -not (Test-WingetInstalled "Microsoft.DotNet.SDK.$_") })
  $existing = @(@($supported) + @(Get-InstalledDotnetMajors) | Where-Object { $new -notcontains $_ } |
      Sort-Object -Unique -Descending)
  Install-WingetPackages @(Get-DotnetSdkPackages $new)
  Update-WingetPackages @(Get-DotnetSdkPackages $existing)
}

# ---------- Ruby ----------

# The plain RubyInstaller ids winget offers (RubyInstallerTeam.Ruby.<major>.<minor>), newest first. A read-only
# lookup, so it runs in dry-run too.
function Get-RubyIds {
  [OutputType([string[]])]
  param()
  $PSNativeCommandUseErrorActionPreference = $false
  $output = (winget search --id RubyInstallerTeam.Ruby --source winget --accept-source-agreements 2>$null) -join "`n"
  [regex]::Matches($output, '\bRubyInstallerTeam\.Ruby\.(\d+)\.(\d+)\b') |
    Sort-Object { [version]"$($_.Groups[1].Value).$($_.Groups[2].Value)" } -Descending |
    ForEach-Object { $_.Value } | Select-Object -Unique
}

function Get-LatestRubyId {
  [OutputType([string])]
  param()
  @(Get-RubyIds) | Select-Object -First 1
}

function Install-Ruby {
  Write-Status 'Installing Ruby...'
  $latest = Get-LatestRubyId
  if (-not $latest) {
    Write-Warn "Couldn't find Ruby's winget packages — skipping"
    return
  }
  Install-WingetPackages @(New-WingetPackage $latest)
}

# Installs a newer Ruby line when one appears and upgrades the newest one. Older lines stay installed, as other
# tools may need them.
function Update-Ruby {
  Write-Status 'Updating Ruby...'
  $ids = @(Get-RubyIds)
  if (-not $ids.Count) {
    Write-Warn "Couldn't find Ruby's winget packages — skipping"
    return
  }
  # Either installed or upgraded, so a dry run doesn't follow "installed" with "not installed".
  if (Test-WingetInstalled $ids[0]) {
    Update-WingetPackages @(New-WingetPackage $ids[0])
  } else {
    Install-WingetPackages @(New-WingetPackage $ids[0])
  }
  foreach ($old in $ids | Select-Object -Skip 1) {
    if (Test-WingetInstalled $old) {
      Write-Warn "Ruby $($old -replace '^RubyInstallerTeam\.Ruby\.', '') is still installed — uninstall it with winget when nothing needs it"
    }
  }
}

# ---------- Python ----------

# Windows' App Installer adds python.exe and python3.exe aliases to %LOCALAPPDATA%\Microsoft\WindowsApps that only
# offer the Microsoft Store. That folder usually comes before ~\.local\bin on the user PATH, so while the aliases
# are on, python doesn't run uv's Python. A new shell's PATH is the machine PATH then the user PATH, so their
# saved order decides; this process's PATH has the tool folders first and would always find uv's.
function Test-PythonStoreAlias {
  [OutputType([bool])]
  param()
  foreach ($scope in 'Machine', 'User') {
    $value = Get-PersistedEnvironmentVariable 'Path' $scope
    if (-not $value) { continue }
    foreach ($entry in $value -split ';' | Where-Object { $_ }) {
      $dir = [Environment]::ExpandEnvironmentVariables($entry).TrimEnd('\')
      if (Test-Path -LiteralPath (Join-Path $dir 'python.exe') -PathType Leaf) {
        return $dir -like '*\Microsoft\WindowsApps'
      }
    }
  }
  $false
}

# ---------- fnm and VS Code ----------

# winget's Node LTS is the system Node, which programs started outside a shell need on PATH; fnm only steps in
# for projects that ask for another version.
function Set-FnmDefaultSystem {
  Write-Status "Making the system Node fnm's default..."
  if (-not (Test-Command fnm)) {
    Write-Skip 'fnm is not installed — skipping'
    return
  }
  if ((Get-FnmDefault) -eq 'system') {
    Write-Skip "fnm's default is already the system Node"
    return
  }
  Invoke-Step 'fnm default system'
  Write-Ok "fnm's default is now the system Node"
}

# Installs the extensions in vscode/extensions.txt that VS Code doesn't have. Extras stay, and VS Code updates
# extensions itself.
function Install-VsCodeExtensions {
  Write-Status 'Installing VS Code extensions...'
  if (-not (Test-Command code)) {
    Write-Skip 'VS Code is not installed — skipping'
    return
  }
  $wanted = @(Get-Content -LiteralPath "$(Get-RepoDir)/vscode/extensions.txt" | ForEach-Object { $_.Trim() } |
      Where-Object { $_ -and -not $_.StartsWith('#') })
  $PSNativeCommandUseErrorActionPreference = $false
  $installed = @(code --list-extensions 2>$null)
  # -notcontains ignores case, as extension ids do.
  $missing = @($wanted | Where-Object { $installed -notcontains $_ })
  if (-not $missing.Count) {
    Write-Skip 'Every extension in vscode/extensions.txt is installed'
    return
  }
  $code = Invoke-NativeCommand 'code' @($missing | ForEach-Object { '--install-extension', $_ })
  if ($code -eq 0) {
    Write-Ok "Installed $($missing.Count) VS Code extensions: $($missing -join ', ')"
  } else {
    Write-Warn "VS Code couldn't install every extension (exit code $code): $($missing -join ', ')"
  }
}

# ---------- Tools with their own installers ----------

function Install-ClaudeCodeWindows {
  Write-Status 'Installing Claude Code...'
  if (Test-Command claude) {
    Write-Skip 'Claude Code is already installed'
    return
  }
  Invoke-Step 'irm https://claude.ai/install.ps1 | iex'
  Write-Ok 'Claude Code installed'
  Write-Warn "Run 'claude' and follow the sign-in steps — see claude/README.md"
}

# The herdr TUI. Its installer is written for Windows PowerShell.
function Install-HerdrWindows {
  Write-Status 'Installing herdr...'
  if (Test-Command herdr) {
    Write-Skip 'herdr is already installed'
    return
  }
  Invoke-Step 'powershell -ExecutionPolicy Bypass -c "irm https://herdr.dev/install.ps1 | iex"'
  Write-Ok "herdr installed (run 'herdr' to start)"
}

# The Herdr desktop app, which installs herdr-core with it and updates itself.
function Install-HerdrApp {
  Write-Status 'Installing the Herdr app...'
  $app = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Programs/herdr-app/herdr-app.exe'
  if (Test-Path -LiteralPath $app) {
    Write-Skip 'The Herdr app is already installed'
    return
  }
  Invoke-Step 'powershell -c "irm https://releases.herdr.dev/app/install.ps1 | iex"'
  Write-Ok 'The Herdr app installed'
}

Export-ModuleMember -Function Get-SupportedDotnetMajors, Install-DotnetSdks, Update-DotnetSdks, Get-LatestRubyId, Install-Ruby,
  Update-Ruby, Test-PythonStoreAlias, Set-FnmDefaultSystem, Install-VsCodeExtensions, Install-ClaudeCodeWindows, Install-HerdrWindows, Install-HerdrApp
