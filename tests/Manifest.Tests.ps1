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
  Import-Module "$PSScriptRoot/../lib/Manifest.psm1" -Force

  # Builds a git repo with the given manifest entries and files (path → content); returns its path.
  function New-TestRepo {
    param([object[]]$Entries, [hashtable]$Files, [string]$GitIgnore = '')
    $repo = Join-Path $tmp 'repo'
    New-Item -ItemType Directory -Path $repo | Out-Null
    git -C $repo init -q
    @{ entries = $Entries } | ConvertTo-Json -Depth 5 | Set-Content -Path "$repo/dotfiles.json"
    if ($GitIgnore) { Set-Content -Path "$repo/.gitignore" -Value $GitIgnore }
    foreach ($path in $Files.Keys) {
      $full = Join-Path $repo $path
      New-Item -ItemType Directory -Force -Path (Split-Path $full) | Out-Null
      Set-Content -Path $full -Value $Files[$path]
    }
    $repo
  }
}

Describe 'Get-ManagedFiles' {
  BeforeEach {
    $savedHome = $env:HOME
    $tmp = (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())).Replace('\', '/')
    New-Item -ItemType Directory -Path $tmp | Out-Null
    $env:HOME = "$tmp/home"
  }

  AfterEach {
    $env:HOME = $savedHome
    Remove-Item -Recurse -Force $tmp
  }

  It 'maps a file entry to its expanded target' {
    $repo = New-TestRepo -Entries @(@{ source = 'bash/.bashrc'; linux = '~/.bashrc'; windows = '~/.bashrc' }) -Files @{ 'bash/.bashrc' = 'x' }
    $files = @(Get-ManagedFiles $repo)
    $files.Count | Should -Be 1
    $files[0].Source | Should -Be 'bash/.bashrc'
    $files[0].Target | Should -Be "$tmp/home/.bashrc"
    $files[0].DirectoryEntry | Should -BeNullOrEmpty
  }

  It 'expands a directory entry to its files' {
    $repo = New-TestRepo -Entries @(@{ source = 'skills'; linux = '~/.skills'; windows = '~/.skills' }) -Files @{
      'skills/a/SKILL.md' = 'a'
      'skills/b/x.md' = 'b'
    }
    git -C $repo add skills/a/SKILL.md
    $files = @(Get-ManagedFiles $repo | Sort-Object Source)
    $files.Source | Should -Be @('skills/a/SKILL.md', 'skills/b/x.md')
    $files.Target | Should -Be @("$tmp/home/.skills/a/SKILL.md", "$tmp/home/.skills/b/x.md")
    $files[0].DirectoryEntry.Source | Should -Be 'skills'
  }

  It 'drops excluded and gitignored files' {
    $repo = New-TestRepo -Entries @(@{ source = 'skills'; linux = '~/.skills'; windows = '~/.skills'; exclude = @('synced/**') }) -GitIgnore 'skills/tmp.log' -Files @{
      'skills/keep.md' = 'k'
      'skills/synced/s.md' = 's'
      'skills/tmp.log' = 'l'
    }
    @(Get-ManagedFiles $repo).Source | Should -Be @('skills/keep.md')
  }

  It 'skips entries with no key for this OS' {
    $otherOs = if ($IsWindows) { 'linux' } else { 'windows' }
    $repo = New-TestRepo -Entries @(@{ source = 'other.txt'; $otherOs = '~/other.txt' }) -Files @{ 'other.txt' = 'o' }
    @(Get-ManagedFiles $repo).Count | Should -Be 0
  }

  It 'real manifest has a windows key for every entry the spec lists' {
    $manifest = Get-Content -Raw "$PSScriptRoot/../dotfiles.json" | ConvertFrom-Json
    $windows = @($manifest.entries | Where-Object { $_.PSObject.Properties['windows'] } |
        ForEach-Object { "$($_.source) -> $($_.windows)" })
    $windows | Should -Be @(
      'git/.gitconfig -> ~/.gitconfig'
      'starship/starship.toml -> ~/.config/starship.toml'
      'herdr/config.toml -> %APPDATA%/herdr/config.toml'
      'claude/settings.json -> ~/.claude/settings.json'
      'claude/CLAUDE.md -> ~/.claude/CLAUDE.md'
      'powershell/Microsoft.PowerShell_profile.ps1 -> @DOCUMENTS@/PowerShell/Microsoft.PowerShell_profile.ps1'
      'powershell/Microsoft.PowerShell_profile.ps1 -> @DOCUMENTS@/WindowsPowerShell/Microsoft.PowerShell_profile.ps1'
      'windows-terminal/settings.json -> %LOCALAPPDATA%/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json'
      'vscode/settings.json -> %APPDATA%/Code/User/settings.json'
      'vscode/keybindings.json -> %APPDATA%/Code/User/keybindings.json'
      'wsl/.wslconfig -> ~/.wslconfig'
      'herdr-app/settings.json -> ~/.config/herdr-app/settings.json'
      'herdr-app/themes/dracula.json -> ~/.config/herdr-app/themes/dracula.json'
      'herdr-app/layouts/my-main.json -> ~/.config/herdr-app/layouts/my-main.json'
      'herdr-app/mods/tab-autoname -> ~/.config/herdr-app/mods/tab-autoname'
    )
  }

  It 'real manifest lists every dotfile in the tool folders' -Skip:(-not $IsLinux) {
    $repo = Resolve-Path "$PSScriptRoot/.."
    $toolFiles = git -C $repo ls-files --cached --others --exclude-standard bash git starship superfile herdr opencode |
      Where-Object { (Test-Path -LiteralPath (Join-Path $repo $_)) -and (Split-Path $_ -Leaf) -ne 'README.md' }
    $expected = @($toolFiles) + 'claude/settings.json', 'claude/CLAUDE.md' | Sort-Object
    @(Get-ManagedFiles $repo).Source | Sort-Object | Should -Be $expected
  }
}

Describe 'Home placeholder' {
  It 'Expand-HomePlaceholder fills every token' {
    Expand-HomePlaceholder '@HOME@/a @HOME@/b' '/home/u' | Should -Be '/home/u/a /home/u/b'
  }

  It 'ConvertTo-HomePlaceholder replaces the home path before / and "' {
    ConvertTo-HomePlaceholder '"/home/u/x" /home/u' '/home/u' | Should -Be '"@HOME@/x" @HOME@'
  }

  It 'ConvertTo-HomePlaceholder leaves a longer username alone' {
    ConvertTo-HomePlaceholder '/home/u2/x' '/home/u' | Should -Be '/home/u2/x'
  }

  It 'Expand-Placeholders fills @HOME@ and @DOTFILES@' {
    Expand-Placeholders '@DOTFILES@/a @HOME@/b' '/home/u' '/home/u/.dotfiles' | Should -Be '/home/u/.dotfiles/a /home/u/b'
  }

  It 'ConvertTo-Placeholders turns the repo path into @DOTFILES@ before the home path' {
    ConvertTo-Placeholders '"/home/u/.dotfiles/a" /home/u/b' '/home/u' '/home/u/.dotfiles' | Should -Be '"@DOTFILES@/a" @HOME@/b'
  }

  It 'ConvertTo-Placeholders leaves a longer repo folder name alone' {
    ConvertTo-Placeholders '/home/u/.dotfiles2/x' '/home/u' '/home/u/.dotfiles' | Should -Be '@HOME@/.dotfiles2/x'
  }

  It 'both placeholders round-trip' {
    $text = "dirs = `"@DOTFILES@/plugins`"`nhome = '@HOME@/x'"
    ConvertTo-Placeholders (Expand-Placeholders $text '/home/u' '/home/u/.dotfiles') '/home/u' '/home/u/.dotfiles' | Should -Be $text
  }

  It 'placeholder round-trips' {
    $text = "path = `"@HOME@/a`"`nPATH=@HOME@/bin:`$PATH`nhome: '@HOME@'"
    ConvertTo-HomePlaceholder (Expand-HomePlaceholder $text '/home/u') '/home/u' | Should -Be $text
  }
}

Describe 'Placeholders on Windows' -Skip:(-not $IsWindows) {
  It 'ConvertTo-Placeholders turns <Live> into <Expected>, each Windows form of home' -ForEach @(
    @{ Live = '"C:/Users/x/a"'; Expected = '"@HOME@/a"' }
    @{ Live = '"C:\Users\x\a"'; Expected = '"@HOME@\a"' }
    @{ Live = '"C:\\Users\\x\\a"'; Expected = '"@HOME@\\a"' }
    @{ Live = '"c:/users/X/a"'; Expected = '"@HOME@/a"' }
  ) {
    ConvertTo-Placeholders $Live 'C:/Users/x' 'C:/Users/x/.dotfiles' | Should -BeExactly $Expected
  }

  It 'ConvertTo-Placeholders turns the repo path into @DOTFILES@ before home in every form' {
    $live = 'C:/Users/x/.dotfiles/a C:\Users\x\.dotfiles\a "C:\\Users\\x\\.dotfiles\\a" c:/USERS/x/.DOTFILES/a'
    $expected = '@DOTFILES@/a @DOTFILES@\a "@DOTFILES@\\a" @DOTFILES@/a'
    ConvertTo-Placeholders $live 'C:/Users/x' 'C:/Users/x/.dotfiles' | Should -BeExactly $expected
  }

  It 'ConvertTo-Placeholders leaves C:\Users\x2 alone' {
    $live = 'C:/Users/x2/a C:\Users\x2\a "C:\\Users\\x2\\a"'
    ConvertTo-Placeholders $live 'C:/Users/x' 'C:/Users/x/.dotfiles' | Should -BeExactly $live
  }

  It 'Expand-Placeholders writes forward slashes in a JSON string' {
    $json = Expand-Placeholders '{"dirs":"@DOTFILES@/claude/local-plugins"}' 'C:/Users/x' 'C:/Users/x/.dotfiles'
    $json | Should -BeExactly '{"dirs":"C:/Users/x/.dotfiles/claude/local-plugins"}'
    ($json | ConvertFrom-Json).dirs | Should -BeExactly 'C:/Users/x/.dotfiles/claude/local-plugins'
  }
}
