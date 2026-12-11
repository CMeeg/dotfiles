# Stage 3: Windows in the dotfiles scripts — implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `install.ps1`, `update.ps1`, `sync.ps1` and `retire.ps1` set up and update a Windows 11 machine the way they do Debian, from the same repo and modules.

**Architecture:** The shared modules in `lib/` become OS-aware where they touch paths, shells and line endings, without changing what they do on Linux. Windows-only work lives in its own modules (winget packages, Windows tools, Windows settings), called from the same scripts, which pick the steps for the OS they run on. The repo is first reorganised to `<tool>/<file name>` and the Linux retire steps are pruned, so the Windows work starts from less code.

**Tech Stack:** PowerShell 7 (and Windows PowerShell 5.1 for `bootstrap.ps1` and `windows/remove-chocolatey.ps1`), Pester 6, git, winget, uv.

**Spec:** [`docs/superpowers/specs/2026-11-06-cross-platform-dotfiles-design.md`](../specs/2026-11-06-cross-platform-dotfiles-design.md), section "Stage 3 design" (every decision this plan builds is there, with its reasons). Inputs: the [personal laptop's](./2026-11-27-stage-2-windows-setup.md) and [work laptop's](./2026-11-28-stage-2-windows-setup-work-laptop.md) Stage 2 records.

## Global Constraints

- **Linux behaviour doesn't change** except where a task says so (the pruned retire steps, uv and pnpm on Linux, the plugin path move). The Linux test suite passes after every task.
- **Git:** agents don't stage, commit, push, stash, pull or switch branches, and move or delete files with plain file operations. Each task ends at a checkpoint where the developer reviews `git diff` and commits.
- **This machine is live:** agents install, uninstall, update or reconfigure nothing, and run `install.ps1`, `update.ps1`, `sync.ps1` (without `-WhatIf`), `retire.ps1` and `remove-chocolatey.ps1` only when the developer asks. Read-only checks go to the developer first as a numbered list. Anything needing admin is the developer's.
- **Secrets:** never read or print `~/.secrets`, `~/.secrets.ps1`, `~/.gitconfig.local`, SSH private keys, `*.token` files or credential files.
- **File style (`AGENTS.md`):** 2-space indent for JSON, JSONC, YAML, TOML, PowerShell; scripts and modules start with `Set-StrictMode -Version Latest` and `$ErrorActionPreference = 'Stop'`; Markdown isn't hard-wrapped; files stay LF (check with `tr -cd '\r' < <file> | wc -c`), except `windows-terminal/settings.json`, which is 4-space (Terminal's format).
- **Output:** the existing `Write-Status` (`•`), `Write-Ok` (`✓`), `Write-Skip` (`-`), `Write-Warn` (`!`) and `Write-Dry` (`~`) lines. `-WhatIf` changes nothing on either OS.
- **Docs:** placeholders (`<user>`, `<host>`, `<distro>`) outside `docs/superpowers/plans/`.
- **Names marked *provisional* in the spec** (`@DOCUMENTS@`, `PROJECTS_DIR`, `.gitconfig.local`, the distro name `Debian`) are used as written; a rename later is done everywhere at once.
- **Windows PowerShell 5.1 scripts** (`bootstrap.ps1`, `windows/remove-chocolatey.ps1`) are ASCII-only source, writing `•`, `✓`, `—` as `[char]` codes (5.1 reads BOM-less UTF-8 as ANSI). `bootstrap.ps1 -WhatIf` installing PowerShell 7 is the one stated exception to "`-WhatIf` changes nothing", as for `bootstrap.sh`.
- **Tests run on both OSes:** `pwsh -c 'Invoke-Pester tests'` on Windows and in WSL (each from its own clone; the developer pushes and pulls between them).

## Review Focus

1. **A home path whose case differs between config and `GetFolderPath`** (`C:\Users\Name` vs `c:\users\name`): copy-back and state still match it. Test in Task 3.
2. **A live file with mixed CRLF and LF lines**: compared as LF, reported once, copied back as LF. Test in Task 5.
3. **A Windows target whose parent folder doesn't exist yet** (Terminal's `LocalState` before Terminal's first start, `%APPDATA%\herdr`): sync creates it, as on Linux. Test in Task 6.
4. **A winget install that fails or is cancelled at its UAC prompt**: the step warns with the id and the run carries on to the next package, rather than stopping the whole install. Test in Task 8.
5. **`PATH` in the running script after winget installs a tool** (a fresh machine): later steps find the new tool without a new terminal. Test in Task 8.

## Files

| File | Responsibility | Tasks |
|---|---|---|
| `dotfiles.json` | the manifest, with `windows` keys | 1, 6 |
| `lib/Common.psm1` | paths, output, `Invoke-Step`, file I/O for both OSes | 2, 3, 7 |
| `lib/Manifest.psm1` | manifest entries, targets, placeholders | 3, 4, 6 |
| `lib/State.psm1` | last-applied copies, ignores, backups | 3 |
| `lib/Sync.psm1` | sync's apply, merge, report and copy-back | 2, 5 |
| `lib/Retire.psm1` | retire steps per OS | 2, 11 |
| `lib/Setup.psm1` | setup actions (Linux, plus the OS dispatch) | 2, 10 |
| `lib/Tools.psm1` | read-only lookups about Linux tools | 9 |
| `lib/Winget.psm1` (new) | winget lookups, installs and upgrades of a package list | 8 |
| `lib/WindowsPackages.psm1` (new) | the Windows package list | 8 |
| `lib/WindowsEnvironment.psm1` (new) | registry and persisted-environment wrappers, and refreshing the process `PATH` | 8 (used by 10, 11) |
| `lib/WindowsTools.psm1` (new) | Windows tools with their own installers and lookups (.NET, Ruby, uv, Claude Code, herdr, Herdr app, VS Code extensions, fnm) | 9 |
| `lib/WindowsSettings.psm1` (new) | Windows setup actions, registry and user-environment wrappers, elevation | 10 |
| `install.ps1`, `update.ps1`, `retire.ps1`, `sync.ps1` | per-OS step lists | 2, 7, 9, 10, 11 |
| `bootstrap.ps1` (new) | Windows bootstrap, Windows PowerShell 5.1 | 12 |
| `windows/remove-chocolatey.ps1` (new, temporary) | the one-off Chocolatey removal | 13 |
| config files (`git/.gitconfig`, `windows-terminal/settings.json`, `powershell/…`, `claude/settings.json`) | content changes the design decided | 6 |
| `tests/*` | both OSes | every task |
| docs | `AGENTS.md`, `README.md`, `windows/README.md`, `wsl/README.md`, `linux/README.md`, `claude/README.md` | each task updates what it changes; 14 finishes |

---

### Task 1: Reorganise the repo to `<tool>/<file name>`

A move that keeps behaviour (spec: repo layout).

**Files:** move as in the spec's table (`starship/starship.toml`, `superfile/config.toml`, `herdr/config.toml`, `opencode/{opencode.jsonc,cli.json,README.md}`, `claude/{settings.json,CLAUDE.md,local-plugins/}`, `herdr-app/{settings.json,themes/,layouts/,mods/}`); modify `dotfiles.json`, `.gitignore`, `claude/settings.json` (`CLAUDE_CODE_PLUGIN_DIRS`), `opencode/opencode.jsonc` (`skills`), `AGENTS.md`, `claude/README.md`, `linux/README.md`, `windows/README.md`, `opencode/README.md`, `tests/Manifest.Tests.ps1`, `tests/Setup.Tests.ps1`.

**Interfaces:** Produces the new source paths that every later task uses.

- [x] **Step 1:** Replace `tests/Manifest.Tests.ps1`'s "real manifest covers every stow package file" with `It 'real manifest lists every dotfile in the tool folders'`: every file (tracked or untracked but not ignored: `git ls-files --cached --others --exclude-standard`, so the test also passes before moved files are staged) under `bash/`, `git/`, `starship/`, `superfile/`, `herdr/`, `opencode/` (except `README.md`) and `claude/settings.json`, `claude/CLAUDE.md` is a `source` in `dotfiles.json`. Run it: fails (old paths).
- [x] **Step 2:** Move the files with plain file operations (not `git mv`); update `dotfiles.json` sources (targets unchanged), the `.gitignore` allowlist (`claude/*` with `!claude/settings.json`, `!claude/CLAUDE.md`, `!claude/README.md`, `!claude/local-plugins/`, `!claude/keybindings.json`, `!claude/agents/`, `!claude/commands/`, `!claude/skills/` and `claude/skills/synced/` ignored), `@DOTFILES@/claude/local-plugins` in `claude/settings.json` and every `skills` entry in `opencode/opencode.jsonc`, and each doc and test path (search for `claude/.claude`, `.config/herdr`, `.config/opencode`, `.config/starship`, `.config/superfile`, `herdr-app/.config`).
- [x] **Step 3:** `AGENTS.md` "Working on This Repo": a dotfile goes in `<tool>/<file name>` (subfolders only where the tool has them), replacing "the same relative path it has under `$HOME`".
- [x] **Step 4:** Run `pwsh -c 'Invoke-Pester tests'` on Linux (WSL clone): all pass. Run `git status` and check git shows the moves as renames once staged (`git diff -M --stat` after the developer stages).
- [x] **Step 5:** `pwsh ./sync.ps1 -NoPull -WhatIf` in WSL: only `~/.claude/settings.json` and `~/.config/opencode/opencode.jsonc` would be written (the plugin path); nothing else.
- [x] **Checkpoint:** the developer reviews and commits; after the commit, a real `pwsh ./sync.ps1 -NoPull` in WSL writes those two files and Claude Code and opencode still list the local plugins' skills.
- [x] **The developer's step on each Windows machine** (sync doesn't manage Windows files until Task 6): after pulling, change `CLAUDE_CODE_PLUGIN_DIRS` in `%USERPROFILE%\.claude\settings.json` by hand to the clone's `…/.dotfiles/claude/local-plugins` (forward slashes), or the local plugins stop loading there. Undo: put the old path back. Done on the personal laptop (2026-11-29). Superseded for the work laptop (2026-12-11): the [plugin marketplace plan](./2026-12-10-plugin-marketplace.md) removed `CLAUDE_CODE_PLUGIN_DIRS` in favour of the `cmeeg` marketplace, and its Task 2 Step 4 covers the work laptop's next sync.

### Task 2: Prune the Linux retire steps and the stow hooks

Changes existing behaviour, agreed in the spec (retire steps).

**Files:** modify `lib/Retire.psm1`, `lib/Sync.psm1`, `lib/Setup.psm1`, `lib/Common.psm1`, `install.ps1`, `update.ps1`, `tests/Retire.Tests.ps1`, `tests/Sync.Tests.ps1`, `tests/Setup.Tests.ps1`, `linux/README.md`, `README.md`.

**Interfaces:**
- Produces: `Invoke-RetireSteps` (no parameters) that runs `Get-RetireSteps` for the current OS; `Get-RetireSteps` returns the step scriptblocks unrolled, which callers collect with `@(Get-RetireSteps)` (none on Linux after this task). `Test-StowLinksPresent`, `Test-StowLinked`, `Get-RepoLinks`, `Invoke-RetireStow` and the seven tool steps no longer exist.

- [x] **Step 1:** In `tests/Retire.Tests.ps1`, replace the stow and tool contexts with `It 'Invoke-RetireSteps prints its heading and runs no step on Linux'` (output is exactly the `• Retiring removed tools...` line). Delete the sync tests `refuses to write through a link into the repo`, `…a stow-linked parent folder`, `…when the repo path is itself a link`, and the herdr test that relies on the stow check. Run: the new test fails.
- [x] **Step 2:** Remove the steps and hooks listed in the spec (retire steps: "This changes existing code"); remove `Test-LinkInto` from `lib/Common.psm1` if nothing else calls it; keep `Resolve-PhysicalPath` (`Get-RepoDir` calls it) and `Resolve-LinkTarget` (`Resolve-PhysicalPath` calls it). `install.ps1`/`update.ps1`: `-SkipRetire` just prints its skip line.
- [x] **Step 3:** Docs: delete `linux/README.md`'s "Migrating a stow machine" section and its lines about the retire steps removing Caddy, the low-ports sysctl and the Aspire .NET tool; `README.md` no longer mentions stow links. Keep `AGENTS.md`'s "To remove a tool" steps, saying a new step goes in `Get-RetireSteps`'s list, and drop "leftover stow links" from its `retire.ps1` row.
- [x] **Step 4:** Run the suite on Linux: all pass. `pwsh ./install.ps1 -WhatIf` in WSL prints the retire heading with no steps.
- [x] **Checkpoint:** the developer reviews and commits.

### Task 3: Paths on both OSes

Spec: placeholders and paths ("Home on Windows", "Paths inside the scripts use `/`"), sync on Windows ("State folder"), testing ("One suite on both OSes").

**Files:** modify `lib/Common.psm1`, `lib/State.psm1`, `lib/Sync.psm1`, `tests/TestHelpers.psm1`, `tests/Common.Tests.ps1`, `tests/Manifest.Tests.ps1`, `tests/Sync.Tests.ps1`, `tests/Setup.Tests.ps1`, `tests/Tools.Tests.ps1`, `AGENTS.md`; create `tests/State.Tests.ps1`. (`lib/Manifest.psm1` needed no change: its targets come from `Resolve-TargetPath`.)

**Interfaces:**
- Produces in `Common.psm1`:
  - `ConvertTo-SlashPath([string]$Path) -> [string]`: `\` → `/` on Windows; on Linux the path is returned as is, since `\` can be part of a file name there.
  - `Get-HomeDir`: `$env:HOME` if set, else `[Environment]::GetFolderPath('UserProfile')`, through `ConvertTo-SlashPath`.
  - `Get-StateDir`: `$env:DOTFILES_STATE`, else `%LOCALAPPDATA%/dotfiles` on Windows, else `~/.local/state/dotfiles`.
  - `Get-PathComparison -> [StringComparison]`: `OrdinalIgnoreCase` on Windows, `Ordinal` elsewhere.
  - `Test-PathUnder([string]$Path, [string]$Directory) -> [bool]`, using it. (`Test-SamePath` was dropped: nothing compares two single paths; the target sets use a comparer instead.)
  - `Resolve-PhysicalPath` accepting a drive-letter root (`C:/…`).
  - `Resolve-TargetPath` returning a `/` path.
- `State.psm1` uses `Test-PathUnder` for `Get-HomeRelativePath`; sync's target sets use a comparer matching `Get-PathComparison`.

- [x] **Step 1:** Tests (both OSes unless marked):
  - `It 'Get-HomeDir falls back to the user profile folder when HOME is unset'` (Windows: equals `ConvertTo-SlashPath ([Environment]::GetFolderPath('UserProfile'))`).
  - `It 'Get-StateDir is under LOCALAPPDATA on Windows'` (Windows) / `…under ~/.local/state on Linux` (Linux).
  - `It 'Resolve-TargetPath expands %APPDATA% and returns forward slashes'` (Windows).
  - `It 'Resolve-PhysicalPath keeps a drive-letter path'` (Windows: `C:/Windows` → `C:/Windows`).
  - `It 'Get-HomeRelativePath matches home in any case on Windows'` (Review Focus 1: target `C:/USERS/X/.gitconfig` with home `C:/Users/x` → `.gitconfig`; in `tests/State.Tests.ps1`, through `Get-AppliedPath`, as `Get-HomeRelativePath` isn't exported).
  - `TestHelpers.psm1`'s seed manifest gets a `windows` key per entry, the same `~/…` target, and the fixture's temp root uses forward slashes; the Manifest and Sync tests' own fixture entries get `windows` keys too.
  - Run on Windows: these fail, and most existing sync tests fail too (no `windows` keys before the fixture change, `/` vs `\`).
- [x] **Step 2:** Implement the interfaces above; normalise every path where it enters (`Get-HomeDir`, `Get-RepoDir`, `Resolve-TargetPath`, `GetFullPath` results, `Get-ChildItem` `FullName`s in `Get-AppliedTargets`, `Get-IgnoredTargets` and the managed-folder scan); replace `StartsWith(…, Ordinal)` and `[StringComparer]::Ordinal` sets for paths with the comparison helpers.
- [x] **Step 3:** Run the whole suite on Windows and on Linux: all pass (on Windows, tests needing bash fakes are skipped with `-Skip:(-not $IsLinux)` until their Windows counterparts exist: the herdr, sshd and linger blocks, `fnm` and `Get-ToolBinDirectories`, the VS Code merge fake, the `Invoke-Step` and `Add-PathEntry` tests, the real-manifest test (Task 6 adds the Windows one) and the symlink test, as creating links on Windows needs Developer Mode).
- [x] **Checkpoint:** the developer reviews and commits.

### Task 4: Windows forms of the placeholders

Spec: placeholders and paths (forward slashes on apply; three forms on copy-back).

**Files:** modify `lib/Manifest.psm1`, `tests/Manifest.Tests.ps1`.

**Interfaces:**
- Produces: `Expand-Placeholders` unchanged in signature (writes `/` paths, which Task 3's `Get-HomeDir`/`Get-RepoDir` already give).
- `ConvertTo-Placeholders` unchanged in signature, recognising on Windows each of `C:/Users/x`, `C:\Users\x` and `C:\\Users\\x` for both the repo path and home, case-insensitively, followed by `/`, `\`, a quote, whitespace, `:` or the end.

- [x] **Step 1:** Tests (Windows):
  - `It 'ConvertTo-Placeholders turns each Windows form of home into @HOME@'`: `"C:/Users/x/a"`, `"C:\Users\x\a"`, `"C:\\Users\\x\\a"`, `"c:/users/X/a"` → `"@HOME@/a"`, `"@HOME@\a"`, `"@HOME@\\a"`, `"@HOME@/a"`.
  - `It 'ConvertTo-Placeholders turns the repo path into @DOTFILES@ before home in every form'`.
  - `It 'ConvertTo-Placeholders leaves C:\Users\x2 alone'`.
  - `It 'Expand-Placeholders writes forward slashes in a JSON string'`: `"@DOTFILES@/claude/local-plugins"` with repo `C:/Users/x/.dotfiles` → `"C:/Users/x/.dotfiles/claude/local-plugins"`, and the result parses with `ConvertFrom-Json`.
  - Run: they fail.
- [x] **Step 2:** Implement in `ConvertTo-PathToken`: on Windows build the three spellings from the `/` path and match them with `RegexOptions.IgnoreCase`; the lookahead adds `\\`. Linux keeps today's exact-case pattern.
- [x] **Step 3:** Both suites pass.
- [x] **Checkpoint:** the developer reviews and commits.

### Task 5: CRLF read as LF

Spec: sync on Windows ("Line endings").

**Files:** modify `lib/Sync.psm1`, `tests/Sync.Tests.ps1`.

**Interfaces:** Produces `ConvertTo-LfText($Text) -> [string]` (untyped, so a missing file's `$null` stays `$null`) (`\r\n` → `\n`) in `Sync.psm1`, applied to the live text where sync reads it (comparison, merge input, local-change report, copy-back, ignore hash). The repo text and what sync writes are unchanged.

- [x] **Step 1:** Tests (both OSes):
  - `It 'a live file that differs only by CRLF is not a local change'` (live `"a`r`nb`r`n"`, repo `"a`nb`n"`, base the repo text → action `None`, nothing written, summary has 0 local changes).
  - `It 'a CRLF live file with a real change reports only that change and copies back as LF'`.
  - `It 'a live file with mixed line endings is compared as LF'` (Review Focus 2).
  - `It 'merging a CRLF live file writes an LF result'`.
  - Run: they fail.
- [x] **Step 2:** Implement: `$live = ConvertTo-LfText (Read-TextFile $target)` wherever `Invoke-Sync` and `Update-CommittedBases` read a live file, and for new files under managed folders.
- [x] **Step 3:** Both suites pass; the byte-exact unicode tests still pass.
- [x] **Checkpoint:** the developer reviews and commits.

### Task 6: Windows manifest entries and config content

Spec: manifest and targets, per-machine values and secrets, the Terminal format and Debian profile.

**Files:** modify `dotfiles.json`, `lib/Common.psm1` (`@DOCUMENTS@` in `Resolve-TargetPath`, which lives there), `lib/Sync.psm1` (the shared-source guard), `git/.gitconfig`, `windows-terminal/settings.json`, `powershell/Microsoft.PowerShell_profile.ps1`, `claude/settings.json`, `.editorconfig`, `tests/Common.Tests.ps1`, `tests/Manifest.Tests.ps1`, `tests/Sync.Tests.ps1`.

**Interfaces:** Produces `Resolve-TargetPath` expanding a leading `@DOCUMENTS@` to `ConvertTo-SlashPath ([Environment]::GetFolderPath('MyDocuments'))` (Windows only; on Linux an entry whose target uses it has no `linux` key anyway).

- [x] **Step 1:** Tests:
  - `It 'Resolve-TargetPath expands @DOCUMENTS@ to the Documents known folder'` (Windows).
  - `It 'two entries with one source are applied and tracked separately'` (both OSes, fixture with one source and two targets; editing one live copy reports one local change).
  - `It 'sync creates a Windows target whose parent folder is missing'` (Review Focus 3; the fixture target uses `%FIXTURE_APPDATA%/…`, with that variable set in-process to a folder under the fixture's home, since `%APPDATA%` and `GetFolderPath` don't follow `HOME`; fixture targets otherwise stay under `~`).
  - `It 'copies back only the first of two targets that share a source, and reports the second'` (spec: "already copied back from <first target> this run").
  - `It 'real manifest has a windows key for every entry the spec lists'`: `git/.gitconfig`, `starship/starship.toml`, `herdr/config.toml` (`%APPDATA%/herdr/config.toml`), `claude/settings.json`, `claude/CLAUDE.md`, the profile twice (`@DOCUMENTS@/PowerShell/…`, `@DOCUMENTS@/WindowsPowerShell/…`), `windows-terminal/settings.json` (`%LOCALAPPDATA%/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json`), `vscode/settings.json`, `vscode/keybindings.json` (`%APPDATA%/Code/User/…`), `wsl/.wslconfig` (`~/.wslconfig`), the three Herdr app files and the `herdr-app/mods/tab-autoname` directory entry (`~/.config/herdr-app/…`; it excludes `gpui-kit.d.ts` and `jsconfig.json`, which the app's runtime, gpui-shell, writes next to every mod that imports `gpui-kit`), and none for `bash/*`, `superfile/*`, `opencode/*`.
  - Run: they fail.
- [x] **Step 2:** Implement `@DOCUMENTS@` and the shared-source copy-back guard in `Invoke-Sync`; add the `windows` keys.
- [x] **Step 3:** Content, each as the spec states it:
  - `git/.gitconfig` ends with `[include]` / `path = ~/.gitconfig.local` (tab-indented, as the file is).
  - `windows-terminal/settings.json` re-indented to 4 spaces (keys untouched), `profiles.defaults.startingDirectory` `"%PROJECTS_DIR%"`, root `"disabledProfileSources": ["Windows.Terminal.Wsl"]`, the Debian profile replaced by one with a new fixed GUID, `"name": "Debian"`, `"commandline": "wsl.exe -d Debian --cd ~/projects"`, without `source`.
  - `.editorconfig` gets a `[windows-terminal/settings.json]` section with `indent_size = 4`.
  - The profile dot-sources `~/.secrets.ps1` when it exists and loses its Chocolatey block. It stays ASCII-only, as Windows PowerShell 5.1 now loads it too.
  - `claude/settings.json` `permissions.deny` gets `"Read(~/.secrets.ps1)"` after `"Read(~/.secrets)"`.
- [x] **Step 4:** Both suites pass; `pwsh ./sync.ps1 -NoPull -WhatIf` on Windows lists the Windows targets and changes nothing (the developer runs it, or approves it as a read-only check).
- [x] **Checkpoint:** the developer reviews and commits.

### Task 7: Per-OS scripts and runner

Spec: installing and updating on Windows ("`Invoke-Step` picks its shell per OS"), retire steps ("`retire.ps1`, `install.ps1` and `update.ps1` drop `Assert-Linux`").

**Files:** modify `lib/Common.psm1`, `lib/Setup.psm1`, `install.ps1`, `update.ps1`, `retire.ps1`, `tests/Common.Tests.ps1`; create `tests/Install.Tests.ps1` (the `install.ps1 -WhatIf` test, run against a sync fixture so it reads none of the machine's live files); the spec's Basis row on `pwsh -Command` exit codes and `.ps1` fakes is marked verified.

**Interfaces:**
- Produces: `Invoke-Step([string]$Command)`, which on Windows runs `pwsh -NoProfile -Command "`$ErrorActionPreference = 'Stop'; $Command; exit `$LASTEXITCODE"` as a child process (`Stop`, so a command that isn't found fails the step), checks its exit code, and keeps the same dry-run line and `StepFailed` error.
- `Invoke-NativeCommand([string]$Command, [string[]]$Arguments) -> [int]`: runs a native command directly (not through a shell), returns its exit code without throwing, and in dry-run prints the `~` line and returns 0. For callers that sort exit codes (winget, Task 8).
- `Assert-SupportedOs` throws on macOS (no stage targets it) and replaces `Assert-Linux`. `Add-PathEntry`'s comment, which sits above `Assert-Linux` in `lib/Common.psm1`, moves back to `Add-PathEntry`.
- `install.ps1` and `update.ps1` call `Invoke-LinuxInstall`/`Invoke-WindowsInstall` (and `…Update`), private functions in each script holding today's step list and the Windows one; `Start-SudoKeepAlive` runs on Linux only.
- `Setup.psm1`: `Invoke-SetupActions` dispatches by OS here (Linux: today's four; Windows: an empty list that Task 10 fills).

- [x] **Step 1:** Tests (Windows):
  - `It 'Invoke-Step runs a PowerShell command on Windows'` (writes a temp file).
  - `It 'Invoke-Step fails with StepFailed when the last native command exits non-zero'` (`cmd /c exit 3`; proves the `exit $LASTEXITCODE` the spec's Basis lists as unverified).
  - `It 'Invoke-NativeCommand returns the exit code without throwing'` (`cmd /c exit 3` → 3), and on both OSes `It 'Invoke-NativeCommand prints a dry line, runs nothing and returns 0 in dry-run'`.
  - `It 'Invoke-Step never runs bash on Windows'` (a fake `bash.ps1` first on `PATH` that writes a marker file; the marker isn't written).
  - `It 'install.ps1 -WhatIf runs on Windows and prints no apt, sudo, sshd or linger lines'`.
  - Run: they fail.
- [x] **Step 2:** Implement. `Invoke-WindowsInstall` and `Invoke-WindowsUpdate` start with retire, sync and setup-actions steps only; Tasks 8 to 10 add to them in the order the spec gives (retire → tools → sync → setup actions).
- [x] **Step 3:** Both suites pass; `pwsh ./install.ps1 -WhatIf` and `pwsh ./update.ps1 -WhatIf` run cleanly in WSL with the same output as before this task.
- [x] **Checkpoint:** the developer reviews and commits.

### Task 8: The winget package list

Spec: installing and updating on Windows (the list, updates, "Installed?").

**Files:** create `lib/Winget.psm1`, `lib/WindowsPackages.psm1`, `lib/WindowsEnvironment.psm1`, `tests/Winget.Tests.ps1`, `tests/WindowsEnvironment.Tests.ps1`, `tests/fakes/windows/winget.ps1`; modify `install.ps1`, `update.ps1`, `tests/Install.Tests.ps1` (the fake winget, and a check that `-WhatIf` lists packages and installs none).

**Interfaces:**
- `WindowsPackages.psm1`: `Get-WindowsPackages -> [pscustomobject[]]` of `@{ Id; Arguments = [string[]] }`, in the spec's order. Arguments: `Git.Git` → `'--custom', '/COMPONENTS="gitlfs,assoc,assoc_sh"'`; `Microsoft.PowerShell` → none (the MSIX, as 7.7.0 has no MSI; changed from `'--installer-type', 'wix'` in Task 15); `OctasoftLtd.WSLUI` → `'--skip-dependencies'` (its manifest's WSL feature dependency needs administrator rights, `0x8A150019` without it; found in Task 15). Includes `astral-sh.uv`, `OpenJS.NodeJS.LTS`, `Schniz.fnm`, `pnpm.pnpm`, `jqlang.jq`, `DEVCOM.JetBrainsMonoNerdFont`, `Microsoft.Aspire`, `OctasoftLtd.WSLUI` and the others in the spec's list; not .NET, Ruby or the tools with their own installers (Task 9).
- `Winget.psm1` (installs and upgrades through `Invoke-NativeCommand`; the read-only `winget list` runs directly, so a `-WhatIf` preview still shows what's installed; every call with `--source winget --accept-source-agreements`):
  - `Test-WingetInstalled([string]$Id) -> [bool]` (`winget list --id $Id --exact …`; exit 0 → true, `0x8A150014` → false, anything else throws).
  - `Install-WingetPackages([pscustomobject[]]$Packages)`: one `•` heading, a `-` line per installed package, and for each missing one `winget install --id <id> --exact --source winget --accept-package-agreements --accept-source-agreements --silent` plus its arguments; a non-zero exit is a `!` line with the id and the loop carries on.
  - `Update-WingetPackages([pscustomobject[]]$Packages)`: `winget upgrade --id <id> --exact … <the package's arguments>` per installed package; 0 → `✓`, "No applicable update found" (`0x8A15002B`) → `-`, anything else → `!` with the id.
- `WindowsEnvironment.psm1` (the wrappers that Tasks 10 and 11 also use, mocked in tests): `Get-RegistryValue([string]$Path, [string]$Name)`, `Set-RegistryValue([string]$Path, [string]$Name, [int]$Value)`, `Get-PersistedEnvironmentVariable([string]$Name, [ValidateSet('User','Machine')][string]$Scope)`, `Set-UserEnvironmentVariable([string]$Name, [AllowNull()][string]$Value)` (`$null` or empty removes it, passed on as `[NullString]::Value`; the `Set-` wrappers print a `~` line and change nothing in dry-run), and `Update-ProcessPath`, which re-reads the machine and user `Path` and keeps entries the process added.

- [x] **Step 1:** Tests, with the fake `winget.ps1` first on `PATH` recording its arguments and exiting with codes set per test:
  - `It 'installs only the packages winget doesn't list'`.
  - `It 'passes a package's extra arguments to winget install'` (Git's `--custom` value, exact).
  - `It 'a failed or cancelled install warns with the id and carries on'` (Review Focus 4).
  - `It 'upgrades only listed ids and treats no applicable update as up to date'`.
  - `It 'Test-WingetInstalled throws on an unexpected exit code'`.
  - `It 'Update-ProcessPath adds a folder winget put on the user PATH'` (Review Focus 5; the user `Path` read goes through a wrapper mocked with Pester's `Mock`).
  - `It '-WhatIf prints the winget commands and runs none'`.
  - Also: `It 'a .ps1 fake on PATH wins over the real winget.exe'` (spec Basis: unverified).
  - `It 'Set-UserEnvironmentVariable removes a variable when given $null'` (`WindowsEnvironment.Tests.ps1`, against a test-only variable name in the process scope, not the user environment).
  - Run: they fail.
  - Read-only check for the developer to approve: `Test-WingetInstalled` against the real winget for `jqlang.jq` (true) and `DenoLand.Deno` (false), confirming `--source winget` keeps the exit codes.
- [x] **Step 2:** Implement; call `Install-WingetPackages (Get-WindowsPackages)` then `Update-ProcessPath` from `Invoke-WindowsInstall`, and `Update-WingetPackages` from `Invoke-WindowsUpdate`.
- [x] **Step 3:** The Windows suite passes; `pwsh ./install.ps1 -WhatIf` on Windows lists the packages as installed or to install (read-only `winget list` calls; the developer approves the run).
- [x] **Checkpoint:** the developer reviews and commits.

### Task 9: Tools with their own installers and lookups

Spec: tools on Windows; pnpm and uv on Linux.

**Files:** create `lib/WindowsTools.psm1`, `tests/WindowsTools.Tests.ps1`, fakes for `uv`, `code`, `fnm`, `herdr`, `claude` and `dotnet` (each a thin script over `tests/fakes/windows/Invoke-FakeTool.ps1`), and `search` in the winget fake; modify `lib/Tools.psm1` (`Get-ToolBinDirectories` per OS), `lib/Winget.psm1` (its functions no longer print a heading: each caller prints its own), `install.ps1`, `update.ps1`, `tests/Tools.Tests.ps1`, `tests/Install.Tests.ps1` (the Linux `-WhatIf` tests, and Windows' `update.ps1 -WhatIf`).

**Interfaces:** in `WindowsTools.psm1`:
- `Get-SupportedDotnetMajors -> [int[]]`: from `releases-index.json`, channels whose `support-phase` is `active`; on failure a `!` line and the newest installed SDK major.
- `Install-DotnetSdks`: winget-installs `Microsoft.DotNet.SDK.<major>` for each (through `Install-WingetPackages`). It runs in both `install.ps1` and `update.ps1`, so a new major is picked up on update; `update.ps1` then upgrades the installed SDKs with `Update-WingetPackages`.
- `Get-LatestRubyId -> [string]`: the newest `RubyInstallerTeam.Ruby.<major>.<minor>` from `winget search --id RubyInstallerTeam.Ruby --source winget`.
- `Install-Ruby`/`Update-Ruby`: install it if missing; on update, install a newer line and print `! Ruby <old> is still installed — uninstall it with winget when nothing needs it`.
- `Install-UvPython`/`Update-UvPython`: `uv python install --default --preview-features python-install-default` (the flag turns off uv's experimental-feature warning); update also runs `uv python upgrade`. They run on both OSes, so they're functions in `install.ps1` and `update.ps1`, not in `WindowsTools.psm1`.
- `Set-FnmDefaultSystem`: `fnm default system` unless `fnm list` already shows `system default`.
- `Install-VsCodeExtensions`: installs the ids in `vscode/extensions.txt` that `code --list-extensions` doesn't show.
- `Install-ClaudeCodeWindows` (its install script), `Install-HerdrWindows` (its installer, through Windows PowerShell as its docs give it) and `Install-HerdrApp` (its script; no update: it updates itself). The `…Windows` names avoid `install.ps1`'s own Linux `Install-Herdr` and `Install-ClaudeCode`, which would hide a module function of the same name. Updates reuse `update.ps1`'s `Update-ClaudeCode` (`claude update`) and `Update-Herdr` (`herdr update`, skipped inside a herdr session), which work on Windows unchanged.
- `update.ps1` also runs `wsl --update` on Windows (`Update-Wsl`), as the spec's WSL bullet says; this plan had left it out (agreed with the developer, 2026-11-29).

On Linux (`install.ps1`/`update.ps1`): `Install-Uv` (script with `UV_NO_MODIFY_PATH=1`) and the same uv Python steps; `Install-Pnpm` (script with `PNPM_NO_MODIFY_PATH=1`) / `Update-Pnpm` (`pnpm self-update`). `Get-ToolBinDirectories` on Windows: `~/.local/bin`, `%LOCALAPPDATA%/Programs/Herdr/bin`, `%LOCALAPPDATA%/Microsoft/WinGet/Links`; on Linux it also gets `~/.local/share/pnpm/bin` (where `bash/.bashrc` puts pnpm on `PATH`), so a pnpm installed earlier in the run is found. `Get-ToolBinDirectories` and `Get-HerdrCorePath` use `Get-HomeDir` instead of reading `$env:HOME`.

- [x] **Step 1:** Tests (fakes record their arguments):
  - `It 'Get-SupportedDotnetMajors returns the active channels'` (fixture JSON with 11.0 active, 10.0 active, 9.0 eol → `11, 10`).
  - `It 'Get-SupportedDotnetMajors falls back to the newest installed SDK when the lookup fails'`.
  - `It 'Get-LatestRubyId picks the newest line'` (fake search output with 3.4 and 4.0 → `RubyInstallerTeam.Ruby.4.0`).
  - `It 'Update-Ruby installs a newer line and leaves the old one with a hint'`.
  - `It 'Set-FnmDefaultSystem skips when system is already the default'`.
  - `It 'Install-VsCodeExtensions installs only missing extensions'`.
  - Linux: `It 'install.ps1 -WhatIf installs uv and pnpm with their PATH edits turned off'`, `It 'update.ps1 -WhatIf runs uv self update, uv python upgrade and pnpm self-update'`.
  - Run: they fail.
- [x] **Step 2:** Implement and add the calls to the Windows and Linux step lists.
- [x] **Step 3:** Both suites pass; the `-WhatIf` runs on both OSes list the new steps.
- [x] **Checkpoint:** the developer reviews and commits.

### Task 10: Windows setup actions and elevation

Spec: Windows settings as setup actions; admin prompts; per-machine values; Herdr app SSH key.

**Files:** create `lib/WindowsSettings.psm1`, `tests/WindowsSettings.Tests.ps1`; modify `lib/Setup.psm1`, `tests/Setup.Tests.ps1`.

**Interfaces:**
- Consumes: Task 8's `WindowsEnvironment.psm1` wrappers.
- In `WindowsSettings.psm1`: `Invoke-Elevated([string[]]$Commands) -> [bool]` (`Start-Process pwsh -Verb RunAs -Wait -PassThru` with the commands joined into one `-EncodedCommand`, so no quoting is lost, and `$ErrorActionPreference = 'Stop'`; false when declined or when its exit code isn't 0), mocked in tests. `Get-WindowsPowerShellPolicy` wraps the read of Windows PowerShell's policy, so tests mock it.
- `Invoke-WindowsSetupActions`, which runs, in order:
  - `Set-WindowsPowerShellPolicy` (`CurrentUser` `RemoteSigned` through `powershell.exe`, ignoring the override error a process-scope policy causes, then reading the policy back for `✓` or `!`).
  - `Set-ExplorerOptions` (`HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced`: `Hidden` = 1, `HideFileExt` = 0).
  - `Set-ProjectsDirectory` (when unset, sets `PROJECTS_DIR` to the expanded Windows path of `%USERPROFILE%\Projects`, e.g. `C:\Users\<user>\Projects`, saying so; creates the folder it names).
  - `Set-AdminSettings` (checks `HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem` `LongPathsEnabled` and `HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock` `AllowDevelopmentWithoutDevLicense`, sets the ones not 1 in one `Invoke-Elevated`, then reads both again: `✓` for each now 1, `!` naming each still off).
  - `New-WslSshKey` (`ssh-keygen -t ed25519 -N '' -C windows-to-wsl-herdr -f ~/.ssh/id_ed25519_wsl` when missing).
- `Setup.psm1`: `Invoke-SetupActions` on Windows runs `Invoke-WindowsSetupActions`, then `Invoke-HerdrIntegration claude` (called from `Setup.psm1`, where it lives, so the two modules don't import each other); the herdr Claude marker is `herdr-agent-state.ps1` on Windows and `herdr-agent-state.sh` on Linux. The Windows actions print their lines under the shared `• Running setup actions...` heading, as the Linux ones do.

- [x] **Step 1:** Tests (Windows, all with mocked wrappers):
  - `It 'sets nothing and asks for no elevation when every setting is already right'`.
  - `It 'sets long paths and Developer Mode in one elevated call'` (one `Invoke-Elevated` call with both commands).
  - `It 'warns and carries on when elevation is declined'`.
  - `It 'reports a setting the elevated call didn't change as still off'` (the second read returns 0).
  - `It 'sets PROJECTS_DIR to the default only when unset and creates that folder'`.
  - `It 'keeps an existing PROJECTS_DIR such as D:\Projects and creates the folder it names'`, and `It "warns when the PROJECTS_DIR folder can't be created"`.
  - `It "sets Windows PowerShell's policy and Explorer's options when they differ"`.
  - `It 'creates the WSL key only when it is missing'`.
  - `It 'uses the PowerShell hook as the herdr marker on Windows'` (in `tests/Setup.Tests.ps1`, with the Windows fakes).
  - `It '-WhatIf prints the elevated commands and calls nothing'`.
  - Run: they fail.
- [x] **Step 2:** Implement and call `Invoke-SetupActions` after sync on Windows.
- [x] **Step 3:** Both suites pass.
- [x] **Checkpoint:** the developer reviews and commits.

### Task 11: Windows retire steps

Spec: retire steps (Windows steps).

**Files:** modify `lib/Retire.psm1`, `tests/Retire.Tests.ps1`, `lib/WindowsEnvironment.psm1` and `tests/WindowsEnvironment.Tests.ps1` (`Get-UserPath`/`Set-UserPath`: the user `Path` read and written as stored, so its `%VAR%` entries stay variables; .NET's user-scope read expands them and its write stores a plain string).

**Interfaces:** `Get-RetireSteps` on Windows returns `Invoke-RetireAspireScriptInstall` and `Invoke-RetireHerdrInstallerVariables`.
- `Invoke-RetireAspireScriptInstall`: when `~/.aspire/bin` exists and `Microsoft.Aspire` is installed with winget (`Test-WingetInstalled`), delete that folder (the rest of `~/.aspire` stays) and remove its entry from the user `Path` through `Get-UserPath`/`Set-UserPath`. Running programs keep the old `Path` until the next sign-in, which is harmless for a folder that no longer exists. When winget's Aspire isn't installed yet, skip with `- Aspire's script install stays until winget's Aspire is installed`.
- `Invoke-RetireHerdrInstallerVariables`: remove `HC_INSTALLING` and `HERDR_INSTALLING` from the user environment when set.
- Both print their own `~` lines in dry-run and call no `Set-` wrapper then.
- The retire steps run before tools, so on a machine's first Windows install the Aspire step skips, and the next `update.ps1` removes the script copy.

- [x] **Step 1:** Tests (mocked wrappers, fake `winget`):
  - `It 'removes the Aspire script install and its PATH entry once winget's Aspire is installed'`.
  - `It 'keeps the Aspire script install while winget's Aspire is missing'`.
  - `It 'removes the herdr installer variables with NullString, not an empty string'`.
  - `It 'prints one skip line per step when there is nothing to remove'`.
  - `It '-WhatIf removes nothing'`.
  - Run: they fail.
- [x] **Step 2:** Implement.
- [x] **Step 3:** Both suites pass.
- [x] **Checkpoint:** the developer reviews and commits.

### Task 12: `bootstrap.ps1`

Spec: installing and updating on Windows (`bootstrap.ps1`).

**Files:** create `bootstrap.ps1`, `tests/Bootstrap.Tests.ps1`, `tests/fakes/bootstrap/pwsh.cmd` (a `.cmd`, so Windows PowerShell runs it as a program and its exit code passes through; in its own folder, as other tests put `tests/fakes/windows` first on `PATH` and run the real `pwsh`).

**Interfaces:** `bootstrap.ps1 [-WhatIf] [-SkipRetire]`, Windows PowerShell 5.1-compatible (no `?:`, `??`, `&&` or `` `e ``); installs PowerShell 7 with `winget install --id Microsoft.PowerShell --source winget --accept-package-agreements --accept-source-agreements` when `pwsh` isn't found (in `PATH`, the MSIX's alias `%LOCALAPPDATA%\Microsoft\WindowsApps\pwsh.exe`, or an MSI's `$env:ProgramFiles\PowerShell\7\pwsh.exe`), then runs `pwsh -NoProfile -File install.ps1` with its arguments, and exits with its exit code. Under `-WhatIf` it still installs PowerShell, as `bootstrap.sh` does, and says so.

- [x] **Step 1:** Tests: `It 'parses in Windows PowerShell 5.1'` (`powershell.exe -NoProfile -Command` with `[Parser]::ParseFile`, zero errors); `It 'runs install.ps1 with the arguments when pwsh exists'` (a fake `pwsh` first on `PATH` that records its arguments). Also `It 'is ASCII only, …'`. Run: they fail.
- [x] **Step 2:** Implement.
- [x] **Step 3:** Tests pass.
- [x] **Checkpoint:** the developer reviews and commits.

### Task 13: `windows/remove-chocolatey.ps1`

Spec: Chocolatey removal. Starts from the reviewed mock-up (kept in the session's scratch folder; its table is reproduced in the spec).

**Files:** create `windows/remove-chocolatey.ps1`, `tests/RemoveChocolatey.Tests.ps1`, fake `choco.ps1`.

**Interfaces:** `remove-chocolatey.ps1 [-Apply]`, Windows PowerShell 5.1. Its main block checks for an elevated session itself and stops with a message if it isn't, rather than using `#Requires -RunAsAdministrator`, which would also stop the non-elevated tests from dot-sourcing its functions. A plan table maps each package to `Adopt` (with its winget id), `Replace`, `Remove` or `Forget`, as the spec lists for both laptops (including every `dotnet-*` band, runtime and desktop runtime, and the work laptop's `visualstudio2022buildtools`). `Remove` of `python315` and `jetbrainsmono` each check a guard first: uv's `~\.local\bin\python.exe` exists (not what `python` resolves to, since Chocolatey's Pythons come first on the machine `PATH` while they're installed), and GitKraken is no longer the reason to keep the font (`-ForcePython315` and `-ForceJetBrainsMono`; the font check is manual, so that package stays unless the switch is given). Packages are uninstalled in three phases (meta packages such as `git` and `dotnet-10.0-sdk` first, then the programs, then dependencies such as `vcredist*`, `KB*` and the `chocolatey-*` extensions), each in `choco list` order, so a package usually goes before the ones it depends on. The phases don't capture every dependency (on the personal laptop `dotnet-sdk` depends on `dotnet-10.0-sdk`, both meta packages, and choco refuses to uninstall a package that another installed package depends on), so the uninstalls that fail are tried again in further passes while a pass still removes something, and only those still failing get a `!` line. The `.NET` families are matched by name: the newest installed `dotnet-10.0-sdk-Nxx` band is adopted as `Microsoft.DotNet.SDK.10`, the older 10 bands and every .NET 8 and 9 SDK and runtime are removed, and the .NET 10 runtimes are forgotten. The machine and user variables are read and written as stored (`Get-StoredVariable`/`Set-StoredVariable`, mocked in tests), so `%VAR%` entries stay unexpanded. Chocolatey itself goes only when `choco list` is empty: back up `lib`, `bin`, `PATH` and the variables to `%LOCALAPPDATA%\chocolatey-removal-backup` first.

- [x] **Step 1:** Tests (fake `choco` and `winget`, mocked environment wrappers; the script's functions are dot-sourced, with its main block guarded):
  - `It 'previews without -Apply and calls nothing'`.
  - `It 'adopts only when winget sees the program'`.
  - `It 'replaces a portable package by installing with winget before uninstalling'`.
  - `It 'reports a package not in the plan and leaves it'`.
  - `It 'does not remove Chocolatey while packages remain'`.
  - `It 'backs up before deleting the Chocolatey folder'`.
  - `It 'parses in Windows PowerShell 5.1'`, `It 'is ASCII only, …'`.
  - Also: the font and Python guards, the uninstall phases, trying a refused uninstall again once its dependent package is gone (the fake `choco` refuses one while `FAKE_CHOCO_DEPENDS` names an installed dependent) and stopping when a pass removes nothing more, the .NET bands, a failed winget install for a portable package, a failed uninstall, and the preview of Chocolatey's own removal.
  - Run: they fail.
- [x] **Step 2:** Implement.
- [x] **Step 3:** Tests pass (done; also smoke-tested in Windows PowerShell 5.1 with the fakes). The developer runs `powershell -File windows\remove-chocolatey.ps1` (preview) as administrator on the personal laptop and checks every package is in the plan. Done 2026-11-29: all 64 packages are in the plan, winget sees every program to adopt, and only the `python315` and `jetbrainsmono` guards hold packages back.
- [x] **Checkpoint:** the developer reviews and commits.

### Task 14: Docs

Spec: every section's "docs change" notes.

**Files:** `AGENTS.md`, `README.md`, `windows/README.md`, `wsl/README.md`, `linux/README.md`, `claude/README.md`, `gitkraken/README.md`.

- [x] **Step 1:** `README.md`: Windows has `bootstrap.ps1`, `install.ps1` and `update.ps1` too.
- [x] **Step 2:** `AGENTS.md`:
  - Key Commands gets `bootstrap.ps1`.
  - Conventions names winget, not choco.
  - "Folders not listed in `dotfiles.json`" no longer lists `windows/`, `wsl/` and `vscode/` as reference configs.
  - Secrets mentions `~/.secrets.ps1`.
  - Also: Scripts names the two Windows PowerShell 5.1 scripts and their ASCII rule; Key Commands also gets `remove-chocolatey.ps1`; "To add a dotfile" names the `windows` target forms; the tests line covers both OSes, the Windows fakes and the mocked wrappers.
- [x] **Step 3:** `windows/README.md` becomes an "Automated setup" section:
  - Order: install Git, clone, `powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1`.
  - What stays manual: WSL, the `Host <distro>-wsl` entry, `authorized_keys`, the taste settings, clipboard history, the Search exclusion, Workspace Trust, VS Code Settings Sync (turn off *Settings*, *Keyboard Shortcuts* and *Extensions*), `~/.gitconfig.local`, `~/.secrets.ps1`, Windows variables for programs outside a shell, `PROJECTS_DIR` on a machine that differs, Tailscale, NextDNS, the dev proxy and pgAdmin.
  - A "Moving an existing Windows machine over" section: `pwsh ./sync.ps1 -NoPull` without `-InitialApply`, keeping local extras in the merge editor; `install.ps1`; `remove-chocolatey.ps1` as administrator; `update.ps1`.
  - Then the manual reference steps.
- [x] **Step 4:** `claude/README.md`'s Windows "Settings" steps become "sync applies `settings.json` and `CLAUDE.md`".
- [x] **Step 5:** `linux/README.md`'s automated setup mentions uv and pnpm.
- Also: `wsl/README.md` (sync applies `.wslconfig`, the repo's own Debian profile replaces the profile-copying steps, `install.ps1` installs WSL UI, `update.ps1` runs `wsl --update`), and `claude/README.md`'s Secrets list gets `~/.secrets.ps1`. `gitkraken/README.md` already named the Nerd Font on Windows, so it didn't change.
- [x] **Step 6:** Check each changed file's CR count is 0 and links resolve.
- [x] **Checkpoint:** the developer reviews and commits.

### Task 15: End-to-end checks (the developer's runs)

Spec: testing (end-to-end). Each run is the developer's; the agent prepares the commands and records the results in this plan's Addenda and the spec's Basis.

- [x] **Step 1: Windows Sandbox.** The developer turns on Windows Sandbox (optional feature, admin). The agent prepares a `.wsb` file in the scratch folder that maps the Windows clone read-only and a logon script that copies it to the sandbox user's home. Inside: install winget if missing, `bootstrap.ps1`, `install.ps1` (approve each UAC prompt), a second `install.ps1` that prints only `-` lines, `update.ps1`. Record what failed.
  - Result (2026-11-29): bootstrap installed PowerShell 7 and ran `install.ps1`; 27 of 29 winget packages, both .NET SDKs, Ruby, uv's Python, 55 VS Code extensions, Claude Code, herdr and the Herdr app installed, and sync wrote 18 files. The second `install.ps1` printed only `-` lines for the tools, ran the setup actions with one UAC prompt and turned on long paths and Developer Mode. `update.ps1` found every package up to date.
  - Failed because of Sandbox, as expected: Docker Desktop (`0x8A150006`), WSL UI (`0x8A150110`, needs the WSL feature) and `wsl --update` (no VirtualMachinePlatform). Each winget failure warned and the run carried on.
  - Bugs found and fixed: `Set-WindowsPowerShellPolicy` failed under bootstrap's inherited `-ExecutionPolicy Bypass` and stopped the first install before the other setup actions (now ignores the override error and reads the policy back); `Invoke-Step` on Windows passed a command that isn't found (`ssh-keygen`, missing in Sandbox, then a false `✓ Created ~/.ssh/id_ed25519_wsl`; now runs the command with `$ErrorActionPreference = 'Stop'`); `winget upgrade` of PowerShell failed with `0x8A15008E` as it picked the MSIX (upgrades now pass the install arguments); uv's experimental-feature warning for `--default` (now `--preview-features python-install-default`).
- [x] **Step 2: Personal laptop migration.**
  - `-WhatIf` runs of `sync.ps1`, `install.ps1`, `update.ps1` and `remove-chocolatey.ps1` first.
  - Before `install.ps1`, a one-off cleanup by the developer in Settings → Apps (not a script, so Chrome's "also delete browsing data" box stays visible and unticked): uninstall Chrome (installed outside winget) and WSL UI 0.19.0 (its own installer), which winget can't match to `Google.Chrome` and `OctasoftLtd.WSLUI` (spec: "Programs winget can't match"); afterwards check Chrome's profile and WSL UI's settings are still there.
  - Changes on this machine (2026-12-01), each with its undo:
    - Copied `%LOCALAPPDATA%\wsl-ui` (351 files, 59.8 MB) to the session's scratch folder before uninstalling WSL UI. Undo: delete the copy.
    - The developer uninstalled WSL UI 0.19.0 and Chrome 158 (system-level) in Settings → Apps; Chrome's profile (3.8 GB) and `%LOCALAPPDATA%\wsl-ui` are still there. Undo: `install.ps1` reinstalls both from winget.
    - The developer's first plain sync: 10 conflicts, as this machine had no last-applied copies. Every file took the repo's version (the live copies were older or differed only in formatting; Terminal's `opacity` stays 90) except `~/.claude/settings.json`, merged by hand to keep herdr's `SessionStart` hook and GitKraken's plugin and marketplace, and ignored (`i`) as a local change. Sync also wrote `.wslconfig` and the Herdr app's files. Undo: the overwritten files are in `%LOCALAPPDATA%\dotfiles\backup`.
    - The developer's `install.ps1`: everything installed (the 11 other winget packages, the .NET 11 SDK, Ruby 4.0, Python 3.15.2 through uv), `PROJECTS_DIR` set and Developer Mode on, except WSL UI: `0x8A150019` (`APPINSTALLER_CLI_ERROR_COMMAND_REQUIRES_ADMIN`), as its manifest depends on the WSL Windows feature. The developer installed it with `--skip-dependencies` from a normal terminal, which worked, so the package list now passes that flag. Undo: `winget uninstall --id <id>` for each.
    - Afterwards a new Terminal tab failed with `Could not access starting directory "C:\WINDOWS\system32\%PROJECTS_DIR%"`: a `WindowsTerminal.exe` started at sign-in, before `install.ps1` set `PROJECTS_DIR`, kept running after every window was closed and hosted the new windows with its old environment. Ending every `WindowsTerminal.exe` fixed it.
    - Herdr's `ui_font` was switched to the Nerd Font so plain JetBrains Mono could go, but its UI showed broken glyphs, so it was switched back (the v2 and v3 Nerd Fonts are both registered on this laptop, which may be why).
    - The developer's `remove-chocolatey.ps1 -Apply -ForceJetBrainsMono`: 52 of 64 packages handled. 12 uninstalls were refused because a package still installed depended on them (`dotnet-sdk` on `dotnet-10.0-sdk`, then down the chain to `vcredist140`, the KBs and the extensions), so Chocolatey itself stayed. The script now retries refused uninstalls in further passes. Three plain JetBrains Mono files (`JetBrainsMono-Bold`, `-Italic`, `-Regular`) were in use and stayed in `C:\Windows\Fonts`. Not undoable: Chocolatey's package records.
    - The developer's second `remove-chocolatey.ps1 -Apply` (with the retry passes): the 12 remaining packages and Chocolatey itself removed; backup in `%LOCALAPPDATA%\chocolatey-removal-backup`. Left behind: the user `PATH` entry `C:\ProgramData\chocolatey\lib\deno`, the machine `PATH` entries for `C:\Python312`–`C:\Python314` (and their `Scripts`), and Ruby 3.4 (adopted, so still installed and first on `PATH`).
    - After the restart, `python` in a new shell was the Microsoft Store alias (`%LOCALAPPDATA%\Microsoft\WindowsApps` comes before `~\.local\bin` in the user `PATH`), not uv's Python.
    - Fonts: the developer ran a one-off scratch script that backed up to `%LOCALAPPDATA%\jetbrains-fonts-backup` and removed every JetBrains font except winget's (`DEVCOM.JetBrainsMonoNerdFont`, Nerd Fonts 3.3.0, 96 machine-wide files): 128 per-user Nerd Fonts v2 files, 3 per-user v3 files and the 3 plain JetBrains Mono files. All three Nerd Font installs had registered the family name "JetBrainsMono Nerd Font". winget's files have that typographic family name, and "JetBrainsMono NF" as their Win32 (GDI) family name. Undo: import the backup's `fonts-hkcu.reg` and copy the files back.
    - After the font cleanup, Terminal, the Herdr app and VS Code showed the right glyphs. The developer set both Herdr app fonts to `JetBrainsMono NF` (its settings list only the GDI name) and copied that back, and copied back Terminal's settings in Terminal's own layout (`.editorconfig` now also leaves out its final newline).
    - The developer turned off the Store's `python.exe`/`python3.exe` app execution aliases; `python` in a new shell is now uv's 3.15.2 (`~\.local\bin`). `install.ps1` now warns when `python` resolves to the alias. The developer uninstalled Ruby 3.4 with winget, so `ruby` is 4.0. Removed `C:\ProgramData\chocolatey\lib\deno` from the user `PATH` (undo: the old value is in the session's scratch folder). The machine `PATH` entries for `C:\Python312`–`C:\Python314` (whose folders hold only empty `Doc` and `Lib` folders) went with a scratch script the developer ran as administrator (undo: the old machine `PATH` is in `%LOCALAPPDATA%\machine-path-backup.txt`).
    - The developer's `update.ps1`: Aspire's script install retired, `wsl --update` worked without admin (WSL 3.0.5), the other packages upgraded or up to date. PowerShell stayed on the 7.6.10 MSI, reported "up to date": winget's 7.7.0 has no MSI ("Beginning with the PowerShell 7.7.0 release, there is no MSI package available"), so the developer chose the MSIX (spec, 2026-12-01): the package list and `bootstrap.ps1` drop `--installer-type wix`, and `windows/README.md` says how to replace an MSI. azd failed (`0x8A150049`, MSI error 1321: its per-user upgrade couldn't replace the all-users files Chocolatey had installed in `Program Files`), so the developer uninstalled it as administrator and installed it again from a normal terminal: azd 1.40.100 is now per user, in `%LOCALAPPDATA%\Programs\Azure Dev CLI` with a user `PATH` entry. The developer then swapped PowerShell's MSI for the MSIX (7.7.0, run through the `%LOCALAPPDATA%\Microsoft\WindowsApps\pwsh.exe` alias); Terminal's default "PowerShell" profile (source `Windows.Terminal.PowershellCore`) is unchanged.
    - Checks afterwards, changing nothing: `Start-Process pwsh -Verb RunAs` through the MSIX's alias runs elevated and returns the exit code (`exit 3` gave 3), which `Invoke-Elevated` relies on. Terminal applied an `opacity` change made by sync while it was open, straight away. After a restart, `.wslconfig` matches the repo and Debian's sshd answers on Windows' `127.0.0.1:2222` (`localhostForwarding`); `instanceIdleTimeout` wasn't checked separately, as `wsl.exe` clients were open. Git 2.56.1's installer record lists `gitlfs,assoc,assoc_sh`, `git lfs` is 3.8.1, `.sh` opens with Git Bash and `.gitattributes`, `.gitignore` and `.gitmodules` are text files. `python` in Claude Code's shell is uv's 3.15.2; `node` in a new `pwsh`, with and without its profile, is the system Node (v26.14.0 in `C:/Program Files/nodejs`); `winget list` finds the adopted Git as `Git.Git` 2.56.1. Whether an adopted program actually upgraded isn't confirmed, as only the azd failure was kept from the `update.ps1` output.
  - Then the order from Task 14: plain sync first, then `install.ps1`, `remove-chocolatey.ps1 -Apply` and `update.ps1`.
  - Check the spec Basis's unverified rows: Terminal reload without reformatting (change `opacity` in the repo, sync with Terminal open); `JetBrainsMono Nerd Font` in Terminal and VS Code; `python` for Claude Code; `node --version` in a new shell is the system Node; `wsl --update` without admin; Git's components after an upgrade; one adopted program upgrading; `.wslconfig` working (after `wsl --shutdown`).
- [ ] **Step 3: Work laptop migration.** First the one-off cleanup of that machine's leftovers (the spec's "not retire steps", including uninstalling `Python.Python.3.13`, the Python Launcher, `OpenJS.NodeJS.22` and the Store's WSL UI), prepared as a scratch script for the developer, then the same order as Step 2. Also check the WSL-generated Debian profile, and add its `"hidden": true` entry to the repo if it shows up. Before its `install.ps1`, check `winget list --id Google.Chrome --exact --source winget` finds that laptop's Chrome; if it doesn't, uninstall Chrome in the cleanup too, as on the personal laptop. Watch `update.ps1` upgrade `Microsoft.PowerShell` once it's the MSIX: that runs from inside the MSIX's own `pwsh`, which hasn't been tried (the personal laptop moved to the MSIX after its `update.ps1`), and if winget closes the running `pwsh` the rest of the run won't happen.
- [ ] **Step 4:** Update the spec's Basis rows from Unverified to Verified (or record what changed), and correct any spec or doc text the runs proved wrong. The personal laptop's results are in (2026-12-01; `windows/README.md` no longer says to close Terminal before copying its settings); the work laptop's run settles the WSL profile GUID.

### Task 16: Final review

- [x] **Step 1:** A subagent that hasn't seen the conversation reviews the branch against the spec's "Stage 3 design", briefed with the Global Constraints. Check each finding; report the ones that hold with the fix. Done 2026-12-01: all 8 findings held and were fixed. A fresh clone came out CRLF under Git for Windows' `core.autocrlf=true` (now `.gitattributes`); the Store-alias warning checked this process's `PATH`, where `~/.local/bin` is first (now the saved `PATH` order); the Windows `-WhatIf` script tests ran this machine's real herdr (the tool folders now come from `$env:LOCALAPPDATA`, which the tests point at a fixture); the spec's .NET ("active support") and Aspire retire wording; a misplaced comment in `lib/Sync.psm1`; a test name that claimed more than it checked; and `remove-chocolatey.ps1 -Apply` now exits 1 while Chocolatey still has packages.
- [x] **Step 2:** List what was deferred (this plan's Addenda) for the developer to decide on. Done 2026-12-01: the v2 Nerd Fonts and `py.exe` items were already done and are removed, as is `TODO.md`'s stale jq item; the failed-update-step item stays deferred to its own piece of work, and the choco `PATH` cleanup is recorded, not built.

## Addenda

- **Machine profiles** (a local file naming tool groups such as personal and work) were deferred until one Windows list gets in the way (2026-11-29).
- **Delete `windows/remove-chocolatey.ps1`** once both laptops have run it, and the backup folder `%LOCALAPPDATA%\chocolatey-removal-backup` once the developer is happy (the developer's call).
- **Remove the work laptop's Stage 2 record** once this stage no longer needs it (from the personal record's Addenda).
- **A failed update step stops the rest of the run.** `Invoke-Step` throws `StepFailed`, so in the Sandbox run `wsl --update` failing meant `update.ps1` never synced the dotfiles or ran the setup actions (Linux behaves the same). Consider whether tool-update steps such as `wsl --update` should warn and carry on, as the winget steps do (from Task 15 Step 1, 2026-11-29). Deferred to its own piece of work (2026-12-01): it changes existing behaviour on both OSes, so it needs re-testing on both.
- **`remove-chocolatey.ps1` could remove the `PATH` entries its uninstalls leave behind.** On the personal laptop it left the user entry `C:\ProgramData\chocolatey\lib\deno` and the machine entries for `C:\Python312`–`C:\Python314`, removed by hand. Recorded, not built (2026-12-01): the script has one more run, and the work laptop's one-off cleanup can remove that machine's leftovers.
- **The owner's setup-notes gists** still describe Chocolatey and oh-my-posh (from the personal record's Addenda; the developer's, on GitHub).
