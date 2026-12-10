# AGENTS.md

This repository contains dotfiles, setup scripts, and reference configs for setting up **Windows 11**, **WSL 2**, and **Linux (Debian on WSL)**.

It's a personal dotfiles repo: write its docs for its owner, even the parts others may try. The owner's name, usernames and machines belong only in records of what was done (e.g. `docs/superpowers/plans/`) and author metadata; everything else uses placeholders such as `<user>` and `<host>`. The exception is the plugin marketplace's name `cmeeg`, which is part of every plugin id, and the GitHub repo in the commands for using it.

## Conventions

- **Shell**: Bash (`.bashrc` is primary config)
- **Prompt**: Starship with Dracula theme (`starship/starship.toml`)
- **Package managers**: `apt` (Debian), `winget` (Windows)
- **Dotfile management**: `dotfiles.json` lists every managed file and where it goes; `sync.ps1` copies them into place as real files and syncs changes both ways
- **Scripts**: PowerShell 7 (`pwsh`) for `install.ps1`, `update.ps1`, `sync.ps1` and `retire.ps1` on both OSes, with shared modules in `lib/` (the `Windows*` ones only for Windows); bash only for `bootstrap.sh` and Windows PowerShell 5.1 only for `bootstrap.ps1`, which install PowerShell 7, and for the one-off `windows/remove-chocolatey.ps1`. Scripts that run in Windows PowerShell 5.1 keep their source ASCII (it reads a file without a BOM in the ANSI code page) and write symbols such as `•` and `✓` as `[char]` codes
- **Theme**: Dracula throughout
- **Font**: JetBrains Mono / JetBrainsMono Nerd Font
- **File style**:
  - 2-space indent for JSON, JSONC, YAML, TOML, Shell, PowerShell
  - 4-space indent for `.gitconfig`
  - Shell scripts: `set -euo pipefail`, use `#!/usr/bin/env bash`
  - PowerShell scripts and modules: start with `Set-StrictMode -Version Latest` and `$ErrorActionPreference = 'Stop'`
  - Markdown: no hard-wrapping — keep paragraphs (and long bullets) on single lines and let the editor wrap instead
- **Secrets**: Place private env vars in `~/.secrets` (bash sources it) and, on Windows, `~/.secrets.ps1` (the PowerShell profile dot-sources it); neither is in the repo
- **Editor**: VS Code (`code --wait`) as core editor and git editor

## Key Commands

| Command | Description |
|---------|-------------|
| `./bootstrap.sh` | Install PowerShell 7 if it's missing, then run `install.ps1` (arguments pass through, e.g. `-WhatIf`) |
| `powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1 [-WhatIf] [-SkipRetire]` | The same on Windows, from Windows PowerShell 5.1: install PowerShell 7 with winget if it's missing, then run `install.ps1` |
| `pwsh ./install.ps1 [-WhatIf] [-SkipRetire]` | Run the retire steps, install the tools, apply the dotfiles and run the setup actions |
| `pwsh ./update.ps1 [-WhatIf] [-SkipRetire]` | Run the retire steps, update the tools, pull and sync the dotfiles and run the setup actions |
| `pwsh ./sync.ps1 [-NoPull] [-NoPrompt] [-CopyBack] [-WhatIf]` | Pull the repo, apply it to this machine and report local changes, offering to copy each one back into the repo |
| `pwsh ./retire.ps1 -WhatIf` | Preview removing retired tools |
| `powershell -ExecutionPolicy Bypass -File .\windows\remove-chocolatey.ps1 [-Apply]` | One-off, as administrator: move a Windows machine's programs from Chocolatey to winget, then remove Chocolatey (previews without `-Apply`) |
| `pwsh -c 'Invoke-Pester tests'` | Run the tests. Install Pester once with `pwsh -c 'Install-Module Pester -MinimumVersion 6.0 -Scope CurrentUser -Force'` |

## Working on This Repo

- To add a dotfile, put it in the repo at `<tool>/<file name>`, in a folder named for its tool (e.g. `herdr/config.toml`), with subfolders only where the tool has them itself (e.g. `herdr-app/themes/dracula.json`), and add an entry to `dotfiles.json` with its `source` and a `linux` and/or `windows` target (`~/…`, `%VAR%/…`, or on Windows `@DOCUMENTS@/…` for the Documents folder, which OneDrive may move). Two targets for one source are two entries. Then run `pwsh ./sync.ps1 -NoPull`. An entry whose source is a folder manages every file under it; files other tools add there show up as new local files until excluded with an `exclude` glob.
- The scripts work on their own clone: `DOTFILES_REPO` defaults to the folder they're in, so a clone outside `~/.dotfiles` works.
- Folders not listed in `dotfiles.json` (e.g. `dev-proxy/`, `tailscale/`, `gitkraken/`) are reference configs and docs; `windows/`, `wsl/` and `linux/` hold each OS's docs beside the files the manifest or scripts use.
- Where a file needs the machine's home path, write `@HOME@`; where it points into this repo (e.g. the plugin marketplace), write `@DOTFILES@`. Sync fills both in when applying and puts them back when copying back (the repo path first, as the clone is usually under home). In YAML, quote a value that starts with `@HOME@` or `@DOTFILES@`, as `@` can't start a plain value.
- The repo holds the intended settings and each machine has real copies. Sync reads the repo's working tree, so `pwsh ./sync.ps1 -NoPull` tries out uncommitted edits. It never commits or pushes: after copying back, review with `git diff` and stage what you want.
- Tools write machine-specific entries into some live files (herdr's hook and GitKraken's marketplace in `~/.claude/settings.json`). They stay local: answer `i` at sync's prompt to ignore them until the file changes, or discard them from the repo after copying back.
- Sync keeps a last-applied copy of each file in `~/.local/state/dotfiles/applied/` and backups in `~/.local/state/dotfiles/backup/` (`%LOCALAPPDATA%\dotfiles\` on Windows; `DOTFILES_STATE` overrides both). Deleting the folder resets tracking.
- To remove a tool, delete its steps from `install.ps1` and `update.ps1`, its entries from `dotfiles.json` and its files from the repo, then add a retire step to `lib/Retire.psm1` and add it to `Get-RetireSteps`'s list. A retire step only removes, never installs, and prints one `-` line when there's nothing to remove.
- `-WhatIf` must change nothing. Each script turns it into `Set-DryRun` and then sets `$WhatIfPreference = $false`; commands that change things go through `Invoke-Step`, and file writes through helpers that check the dry-run flag.
- Tests are Pester tests in `tests/`, run on Windows and in WSL (each from its own clone); a test for one OS is skipped on the other with `-Skip:(-not $IsLinux)` or `-Skip:(-not $IsWindows)`. Tests that would run `sudo`, `apt` or an installed tool (herdr, winget, choco, …) put fakes first on `PATH` so the real ones are never called (bash scripts on Linux, `tests/fakes/windows/*.ps1` on Windows), registry and user-environment writes go through wrappers the tests replace with Pester's `Mock`, and the sync tests run real `git` in temp folders.
- Only commit hand-written Claude Code config under `claude/` (settings, `plugins/`, skills, `CLAUDE.md`, etc.) — never credentials, history, sessions, or plugin caches. `.gitignore` allowlists the safe paths. `claude/plugins` isn't in `dotfiles.json`: Claude Code loads it from the repo as the `cmeeg` marketplace (`.claude-plugin/marketplace.json`, which lists every plugin; a new plugin needs an entry there), and opencode through its `skills` list.
- Deferred work goes in one of two lists: an item about the plan being worked through goes in that plan's "Addenda" section in `docs/superpowers/plans/`; anything else that comes up goes in `TODO.md` at the repo root (gitignored, so it stays on the machine).
