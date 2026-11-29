Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Paths inside the scripts use forward slashes on every OS, and each path is converted where it enters
# (home, the repo, targets, state, and paths .NET or Get-ChildItem hand back).

$script:DryRun = $false

# On Linux a backslash can be part of a file name, so only Windows paths are converted.
function ConvertTo-SlashPath {
  [OutputType([string])]
  param([Parameter(Mandatory)][AllowEmptyString()][string]$Path)
  if ($IsWindows) { return $Path.Replace('\', '/') }
  $Path
}

# Two paths that differ only by case are different files on Linux and the same file on Windows.
function Get-PathComparison {
  [OutputType([StringComparison])]
  param()
  if ($IsWindows) { return [StringComparison]::OrdinalIgnoreCase }
  [StringComparison]::Ordinal
}

# True if $Path is inside $Directory (a whole folder name: /home/u2 isn't inside /home/u).
function Test-PathUnder {
  [OutputType([bool])]
  param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Directory)
  $Path.StartsWith($Directory.TrimEnd('/') + '/', (Get-PathComparison))
}

# $env:HOME rather than PowerShell's $HOME, which doesn't follow later changes to the variable; tests set it.
# Windows doesn't set HOME, so there it's the user profile folder.
function Get-HomeDir {
  [OutputType([string])]
  param()
  $homeDir = if ($env:HOME) { $env:HOME } else { [Environment]::GetFolderPath('UserProfile') }
  ConvertTo-SlashPath $homeDir
}

# The repo's physical path (links resolved), so it reads the same however the clone was reached; @DOTFILES@
# depends on that.
function Get-RepoDir {
  [OutputType([string])]
  param()
  $repo = if ($env:DOTFILES_REPO) { ConvertTo-SlashPath $env:DOTFILES_REPO } else { "$(Get-HomeDir)/.dotfiles" }
  Resolve-PhysicalPath $repo
}

function Get-StateDir {
  [OutputType([string])]
  param()
  if ($env:DOTFILES_STATE) { return ConvertTo-SlashPath $env:DOTFILES_STATE }
  # Windows' place for local app data that isn't roamed, which OneDrive leaves alone.
  if ($IsWindows) { return "$(ConvertTo-SlashPath ([Environment]::GetFolderPath('LocalApplicationData')))/dotfiles" }
  "$(Get-HomeDir)/.local/state/dotfiles"
}

function Resolve-TargetPath {
  [OutputType([string])]
  param([Parameter(Mandatory)][string]$Path)
  if ($Path -eq '~' -or $Path.StartsWith('~/')) {
    $Path = (Get-HomeDir) + $Path.Substring(1)
  } elseif ($Path.StartsWith('@DOCUMENTS@')) {
    # The Documents known folder, which follows OneDrive's redirection (PowerShell's profiles live under it).
    $Path = [Environment]::GetFolderPath('MyDocuments') + $Path.Substring('@DOCUMENTS@'.Length)
  }
  ConvertTo-SlashPath ([Environment]::ExpandEnvironmentVariables($Path))
}

function Set-DryRun {
  param([Parameter(Mandatory)][bool]$Enabled)
  $script:DryRun = $Enabled
}

function Test-DryRun {
  [OutputType([bool])]
  param()
  $script:DryRun
}

# The same escape codes as the bash scripts (bold yellow has no -ForegroundColor equivalent).
function Write-Coloured {
  param([string]$Code, [string]$Text)
  Write-Host "`e[${Code}m$Text`e[0m"
}

function Write-Status { param([string]$Message) Write-Coloured '0;36' "• $Message" }
function Write-Ok { param([string]$Message) Write-Coloured '0;32' "  ✓ $Message" }
function Write-Skip { param([string]$Message) Write-Coloured '1;33' "  - $Message" }
function Write-Warn { param([string]$Message) Write-Coloured '1;33' "  ! $Message" }
function Write-Dry { param([string]$Message) Write-Coloured '0;34' "  ~ $Message" }

# Runs a command line in this OS's shell: bash on Linux, a child PowerShell on Windows (where bash.exe would
# run it inside WSL instead). Throws StepFailed when it exits non-zero.
function Invoke-Step {
  param([Parameter(Mandatory)][string]$Command)
  if (Test-DryRun) {
    Write-Dry $Command
    return
  }
  # The exit code is checked below, so a non-zero exit mustn't throw first and skip the warning.
  $PSNativeCommandUseErrorActionPreference = $false
  if ($IsWindows) {
    # pwsh -Command exits with only 0 or 1 unless the command passes on the last native exit code itself. Stop
    # makes a command that isn't found, or a cmdlet error, exit 1 instead of leaving the exit code at 0.
    & pwsh -NoProfile -Command "`$ErrorActionPreference = 'Stop'; $Command; exit `$LASTEXITCODE"
  } else {
    # pipefail: a failed download in 'curl … | sh' must fail the step, not pass it
    & bash -o pipefail -c $Command
  }
  $exitCode = $LASTEXITCODE
  if ($exitCode -ne 0) {
    $message = "Command failed (exit code $exitCode): $Command"
    Write-Warn $message
    # The id lets scripts tell this already-reported failure apart (see Write-StopReason).
    Write-Error -Message $message -ErrorId 'StepFailed' -Category InvalidResult -ErrorAction Stop
  }
}

# Runs a program directly, not through a shell, and returns its exit code without throwing, for callers that
# tell exit codes apart (e.g. winget's "no applicable update"). In dry-run it prints the command and returns 0.
function Invoke-NativeCommand {
  [OutputType([int])]
  param([Parameter(Mandatory)][string]$Command, [string[]]$Arguments = @())
  if (Test-DryRun) {
    Write-Dry (@($Command) + $Arguments -join ' ')
    return 0
  }
  $PSNativeCommandUseErrorActionPreference = $false
  & $Command @Arguments | Out-Host
  $LASTEXITCODE
}

# Prints why a script stopped, unless Invoke-Step already did.
function Write-StopReason {
  param([Parameter(Mandatory)][Management.Automation.ErrorRecord]$ErrorRecord)
  if ($ErrorRecord.FullyQualifiedErrorId -notlike 'StepFailed*') { Write-Warn $ErrorRecord.Exception.Message }
}

$script:Utf8 = [Text.UTF8Encoding]::new($false)

# Reads a file as UTF-8, byte for byte: no BOM stripping, no line-ending changes. $null if the file is missing.
function Read-TextFile {
  param([Parameter(Mandatory)][string]$Path)
  if (-not [IO.File]::Exists($Path)) { return $null }
  $script:Utf8.GetString([IO.File]::ReadAllBytes($Path))
}

# Writes UTF-8 without a BOM, exactly as given, creating parent folders. Does nothing in dry-run, so callers
# print their own dry-run line. An existing file keeps its mode.
function Write-TextFile {
  param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][AllowEmptyString()][string]$Content)
  if (Test-DryRun) { return }
  [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path)) | Out-Null
  [IO.File]::WriteAllBytes($Path, $script:Utf8.GetBytes($Content))
}

# The absolute path a symlink points to, resolved against the link's folder (it may not exist), or $null
# if $Path isn't a symlink.
function Resolve-LinkTarget {
  [OutputType([string])]
  param([Parameter(Mandatory)][string]$Path)
  $item = Get-Item -Force -LiteralPath $Path -ErrorAction SilentlyContinue
  if (-not $item -or -not $item.LinkTarget) { return $null }
  $destination = $item.LinkTarget
  if (-not [IO.Path]::IsPathRooted($destination)) {
    $destination = Join-Path ([IO.Path]::GetDirectoryName($Path)) $destination
  }
  ConvertTo-SlashPath ([IO.Path]::GetFullPath($destination))
}

# $Path with every link along it resolved, like realpath. The part from the first missing folder on is kept
# as written. The root is / on Linux and a drive such as C:/ on Windows.
function Resolve-PhysicalPath {
  [OutputType([string])]
  param([Parameter(Mandatory)][string]$Path, [int]$Depth = 0)
  if ($Depth -gt 40) { throw "Too many levels of symbolic links: $Path" }
  $fullPath = ConvertTo-SlashPath ([IO.Path]::GetFullPath($Path))
  $root = ConvertTo-SlashPath ([IO.Path]::GetPathRoot($fullPath))
  $parts = $fullPath.Substring($root.Length).Split('/', [StringSplitOptions]::RemoveEmptyEntries)
  # Each step adds "/<part>", so the root goes in without its slash.
  $current = $root.TrimEnd('/')
  for ($i = 0; $i -lt $parts.Count; $i++) {
    $next = "$current/$($parts[$i])"
    $target = Resolve-LinkTarget $next
    if ($target) {
      $next = Resolve-PhysicalPath $target ($Depth + 1)
    } elseif (-not (Test-Path -LiteralPath $next)) {
      return (@($next) + @($parts | Select-Object -Skip ($i + 1))) -join '/'
    }
    $current = $next
  }
  if ($current.Length -gt $root.TrimEnd('/').Length) { $current } else { $root }
}

# Quotes a value for a bash command line run by Invoke-Step.
function ConvertTo-ShellArgument {
  [OutputType([string])]
  param([Parameter(Mandatory)][AllowEmptyString()][string]$Value)
  "'" + $Value.Replace("'", "'\''") + "'"
}

# Asks for the sudo password once, then refreshes the credentials every 60 seconds in the background until
# this PowerShell process exits. Does nothing in dry-run.
function Start-SudoKeepAlive {
  if (Test-DryRun) { return }
  $PSNativeCommandUseErrorActionPreference = $false
  sudo -v
  if ($LASTEXITCODE -ne 0) { throw 'sudo -v failed' }
  $start = [Diagnostics.ProcessStartInfo]::new('bash')
  $start.ArgumentList.Add('-c')
  $start.ArgumentList.Add("while kill -0 $PID 2>/dev/null; do sudo -n true; sleep 60; done >/dev/null 2>&1")
  $start.UseShellExecute = $false
  [void][Diagnostics.Process]::Start($start)
}

# The scripts have steps for Linux and Windows only; on macOS they would run Linux's apt and sudo steps.
function Assert-SupportedOs {
  if ($IsMacOS) { throw 'This script runs on Linux and Windows, not macOS' }
}

# Puts $Directory first on this process's PATH unless it's already there. Installers often put tools in
# folders a fresh login doesn't have on PATH yet, and later steps need to find them.
function Add-PathEntry {
  param([Parameter(Mandatory)][string]$Directory)
  $separator = [IO.Path]::PathSeparator
  if (($env:PATH -split [regex]::Escape($separator)) -ccontains $Directory) { return }
  $env:PATH = "$Directory$separator$env:PATH"
}

function Test-Command {
  [OutputType([bool])]
  param([Parameter(Mandatory)][string]$Name)
  [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

Export-ModuleMember -Function ConvertTo-SlashPath, Get-PathComparison, Test-PathUnder, Get-HomeDir, Get-RepoDir, Get-StateDir, Resolve-TargetPath, Set-DryRun, Test-DryRun,
  Write-Status, Write-Ok, Write-Skip, Write-Warn, Write-Dry, Invoke-Step, Invoke-NativeCommand, Write-StopReason, Read-TextFile, Write-TextFile, Resolve-LinkTarget, Resolve-PhysicalPath,
  ConvertTo-ShellArgument, Start-SudoKeepAlive, Assert-SupportedOs, Add-PathEntry, Test-Command
