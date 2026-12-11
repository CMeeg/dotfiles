# Claude Code plugins as a marketplace — implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Claude Code loads this repo's plugins as the marketplace `cmeeg`, with six plugins on everywhere and three turned on per project, and others can use them in shared projects from GitHub.

**Architecture:** The plugins move to `claude/plugins/` and a root `.claude-plugin/marketplace.json` lists them. The synced `claude/settings.json` swaps `CLAUDE_CODE_PLUGIN_DIRS` for a `directory` marketplace at `@DOTFILES@` and turns on the six plugins, so edits still take effect without copying. A Pester test keeps the marketplace's list in step with the plugin folders.

**Tech Stack:** Claude Code 2.1.341 plugins and marketplaces, PowerShell 7, Pester 6.

**Spec:** [`docs/superpowers/specs/2026-11-06-cross-platform-dotfiles-design.md`](../specs/2026-11-06-cross-platform-dotfiles-design.md), section "Claude Code plugins as a marketplace" (every decision this plan builds is there, with its reasons and Basis).

## Global Constraints

- **Names:** marketplace `cmeeg`; plugin ids `<plugin>@cmeeg`; folder `claude/plugins/<name>/`; marketplace file `.claude-plugin/marketplace.json` at the repo root.
- **On everywhere:** `workflow`, `writing`, `engineering`, `herdr`, `session-status`, `dev-proxy`. **Per project:** `typescript`, `nextjs`, `aspire`.
- **No `version`** in any plugin's `plugin.json`.
- **Behaviour changes on purpose:** sessions stop loading `typescript`, `nextjs` and `aspire` unless a project turns them on, and plugin ids change from `<plugin>@inline` to `<plugin>@cmeeg`. Skill names (`<plugin>:<skill>`) don't change. Nothing else in the scripts changes.
- **Git:** agents don't stage, commit, push, stash, pull or switch branches, and move or delete files with plain file operations. Each task ends at a checkpoint where the developer reviews `git diff` and commits.
- **This machine is live:** agents run `sync.ps1` only with `-WhatIf`, and run no `claude plugin install`, `marketplace add` or `remove` against the real `~/.claude`. The live switch is the developer's (Task 3).
- **Secrets:** never read or print `~/.secrets`, `~/.secrets.ps1`, credential files or a Claude Code config folder's `.credentials.json`.
- **File style (`AGENTS.md`):** 2-space indent for JSON, JSONC and PowerShell; tests start with `Set-StrictMode -Version Latest` and `$ErrorActionPreference = 'Stop'`; Markdown isn't hard-wrapped; files stay LF.
- **Docs:** placeholders (`<user>`, `<host>`) outside `docs/superpowers/plans/`, except the marketplace name `cmeeg` and the GitHub repo in the commands for people using the marketplace (the spec's exception: they're part of every id and source).

## Review Focus

1. **A plugin folder added later but missing from `marketplace.json`** (or listed but deleted): the plugin silently doesn't load. Test in Task 1.
2. **A `version` creeping back into a `plugin.json`** (copied from an older plugin): people using the marketplace stop getting updates until it's bumped. Test in Task 1.
3. **The `.claude-plugin/types/` folder Claude Code generates in `session-status`** after the move: still ignored by git, and the mod still type-checks against it. Checked in Task 1's move.
4. **The live `~/.claude/settings.json` on the personal laptop is an ignored local change** (herdr's hook, GitKraken's plugin and marketplace): sync reports a conflict that has to be merged by hand, keeping those entries. Task 3.
5. **`session-status`'s option (`rotateSeconds: 30`)** is keyed by plugin id in `pluginConfigs`: it must move to `session-status@cmeeg` or the mod falls back to its default. Task 1, checked live in Task 3.

## Files

| File | Responsibility | Tasks |
|---|---|---|
| `claude/plugins/` (moved from `claude/local-plugins/`) | the plugins | 1 |
| `.claude-plugin/marketplace.json` | the marketplace: name, owner, every plugin's source | 1 |
| `claude/plugins/*/.claude-plugin/plugin.json` | each plugin's manifest, without `version` | 1 |
| `tests/Plugins.Tests.ps1` | the marketplace lists exactly the plugin folders; no `version` | 1 |
| `claude/settings.json` | the `cmeeg` folder marketplace, the six plugins, `session-status@cmeeg`'s option | 1 |
| `.gitignore` | allowlists `claude/plugins/` | 1 |
| `opencode/opencode.jsonc` | `skills` paths under `claude/plugins/` | 1 |
| `tests/Manifest.Tests.ps1` | the placeholder test's example path | 1 |
| `claude/README.md`, `AGENTS.md` | how the plugins load, are turned on and are shared | 2 |

### Task 1: Move the plugins and publish them as a marketplace

**Files:** move `claude/local-plugins/` to `claude/plugins/` (including the untracked, ignored `session-status/.claude-plugin/types/`); create `.claude-plugin/marketplace.json`, `tests/Plugins.Tests.ps1`; modify every `claude/plugins/*/.claude-plugin/plugin.json`, `claude/settings.json`, `.gitignore`, `opencode/opencode.jsonc`, `tests/Manifest.Tests.ps1:172-174`.

**Interfaces:** Produces the folder, the marketplace name and the plugin ids Task 2 documents.

- [x] **Step 1: Write `tests/Plugins.Tests.ps1`** with `Describe 'Plugin marketplace'`, reading `$PSScriptRoot/../.claude-plugin/marketplace.json` and the folders under `$PSScriptRoot/../claude/plugins` that contain `.claude-plugin/plugin.json`:
  - `It 'is named cmeeg'`: `$marketplace.name | Should -BeExactly 'cmeeg'`.
  - `It 'lists every plugin folder, and only those'`: the sorted entry names `Should -Be` the sorted folder names, and every entry's `source` `Should -BeExactly "./claude/plugins/$($_.name)"`.
  - `It 'gives no plugin a version'`: no `plugin.json` has a `version` property, and no marketplace entry has one (a version in either pins people to a cached copy).
- [x] **Step 2:** Run `pwsh -c 'Invoke-Pester tests/Plugins.Tests.ps1'`: fails (no marketplace file).
- [x] **Step 3: Move and publish.** Move the folder with a plain file operation. Remove `"version"` from each of the nine `plugin.json` files. Write `.claude-plugin/marketplace.json`: `name` `cmeeg`, `owner.name` the owner's name as in the plugins' `author`, a one-line `description`, and the nine plugins, each `{ "name": "<name>", "source": "./claude/plugins/<name>" }`. In `.gitignore`, `!claude/local-plugins/` becomes `!claude/plugins/`. In `opencode/opencode.jsonc`, each `skills` path becomes `@DOTFILES@/claude/plugins/<plugin>/skills`. In `tests/Manifest.Tests.ps1`'s placeholder test, the example path becomes `claude/plugins`.
- [x] **Step 4: `claude/settings.json`.** Remove `env.CLAUDE_CODE_PLUGIN_DIRS` (and `env` if it's left empty). Add to `extraKnownMarketplaces`: `"cmeeg": { "source": { "source": "directory", "path": "@DOTFILES@" } }`. Add to `enabledPlugins`: `workflow@cmeeg`, `writing@cmeeg`, `engineering@cmeeg`, `herdr@cmeeg`, `session-status@cmeeg`, `dev-proxy@cmeeg`, each `true`. Rename the `pluginConfigs` key `session-status@inline` to `session-status@cmeeg`, with its options unchanged.
- [x] **Step 5: Verify.**
  - `pwsh -c 'Invoke-Pester tests'`: all pass, on Windows and in WSL.
  - `claude plugin validate .` from the repo root: passes. Its only warnings are one per plugin suggesting a `version`, which the spec leaves out on purpose.
  - `git status --short --ignored claude/plugins/session-status/.claude-plugin/types`: still ignored (`!!`).
  - Search the repo (excluding `docs/superpowers/plans/`, `docs/superpowers/specs/`, `.superpowers/` and `.git`) for `local-plugins` and `CLAUDE_CODE_PLUGIN_DIRS`: only `claude/README.md` and `AGENTS.md`, which Task 2 rewrites.
  - `pwsh ./sync.ps1 -NoPull -WhatIf`: only `~/.claude/settings.json` would change, plus opencode's config in WSL (its only target is Linux) (on the personal laptop, settings shows as a conflict, as it's an ignored local change).
- [x] **Checkpoint:** the developer reviews `git diff` and commits (`7ece385`). Until Task 3's sync, new sessions on this machine load no plugins from the repo (the live env var points at the old folder), so Task 2 runs in the session that's already open, or the developer does Task 3's sync first.

### Task 2: Docs

**Files:** modify `claude/README.md` (the Windows "Settings" bullets, the "Config" example, "Skills", "Local plugins", "Status line"), `AGENTS.md`, `lib/Manifest.psm1` (a comment), `opencode/README.md`.

- [x] **Step 1: `claude/README.md`.**
  - "Settings" (Windows): the skills bullet says the plugins load from the clone as the `cmeeg` marketplace, declared as a folder at `@DOTFILES@`, so `git pull` picks up changes; the link to "Local plugins" follows that section's new name.
  - "Config" example: drop the `env` block; show `extraKnownMarketplaces.cmeeg` with a comment.
  - "Skills": new skills go in `claude/plugins/<plugin>/skills/<name>/SKILL.md`; a new plugin also needs an entry in `.claude-plugin/marketplace.json` (the test fails until it has one), a decision on whether it's on everywhere (`enabledPlugins` in `claude/settings.json`), and its `skills/` folder in `opencode/opencode.jsonc`.
  - Rename "Local plugins" to "My plugins" and cover: which are on everywhere and which per project, and why; turning one on in a project for yourself (`claude plugin install <plugin>@cmeeg --scope local`, written to the project's `.claude/settings.local.json`) or off (`"<plugin>@cmeeg": false`); working on a plugin (edits apply at the next session or `/reload-plugins`; the folder declaration wins in shared projects; `claude --plugin-dir <path>` for one session; a throwaway `CLAUDE_CONFIG_DIR` to see what others get); the generated `.claude-plugin/types/` note, kept.
  - New "Using these plugins in a shared project" for whoever sets it up and their collaborators: `claude plugin marketplace add CMeeg/dotfiles --sparse .claude-plugin claude/plugins --scope project` (`--sparse` recommended but not required), then `claude plugin install <plugin>@cmeeg --scope project`, and commit `.claude/settings.json`; each collaborator, once per clone, runs the same `marketplace add` (which adds it on their machine and leaves the committed settings unchanged; installing fails until they have), then installs each plugin with the same command or from `/plugin`; updating with `claude plugin marketplace update cmeeg` and `claude plugin update <plugin>@cmeeg`; and that `claude plugin marketplace remove cmeeg` deletes the declaration from the committed settings.
- [x] **Step 2: `AGENTS.md`.** The "Only commit hand-written Claude Code config" bullet: `claude/plugins/` in place of `local-plugins/`, and the last sentence becomes: `claude/plugins` isn't in `dotfiles.json`: Claude Code loads it from the repo as the `cmeeg` marketplace (`.claude-plugin/marketplace.json`, which lists every plugin; a new plugin needs an entry there), and opencode through its `skills` list. Add to the intro's placeholder sentence that the marketplace name `cmeeg` is the exception, with the GitHub repo in the commands for using it (the Global Constraints' exception). The "local plugin" wording elsewhere (`AGENTS.md`'s placeholder bullet, `lib/Manifest.psm1`'s `@DOTFILES@` comment, `opencode/README.md`) changes to match.
- [x] **Step 3: Verify.** The search from Task 1 Step 5 finds nothing outside records. Every command in the README matches the spec's Basis.
- [x] **Checkpoint:** the developer reviews and commits (`ff32d33`).

### Task 3: The live switch (the developer's runs)

The agent prepares each command and records results in this plan's Addenda and the spec's Basis.

- [x] **Step 1: Personal laptop (Windows).** `pwsh ./sync.ps1 -NoPull`. `~/.claude/settings.json` is a conflict: take the repo's version and keep the local herdr `SessionStart` hook and GitKraken's plugin and marketplace, then ignore (`i`) as before. Undo: the old file is in `%LOCALAPPDATA%\dotfiles\backup`.
- [x] **Step 2: Check it, in a new session.** Personal laptop: all passed on 2026-12-10; opencode is checked in Step 3, as its config only syncs on Linux.
  - `claude plugin list --json`: the six on-everywhere plugins are `@cmeeg`, user scope, enabled, read from the clone (`readFromFolder` under `…/.dotfiles/claude/plugins/`); the other three aren't installed. If the six aren't installed, run `claude plugin install <plugin>@cmeeg` for each and record it (spec Basis's unverified row). The CLI only lists them once the first session after sync has ended, though `/plugin` shows them in that session.
  - `claude plugin marketplace list`: `cmeeg` is a folder at the clone.
  - The session-status row rotates every 30 seconds (its option moved to the new id).
  - In a project that uses Next.js: `claude plugin install nextjs@cmeeg --scope local`; a session there lists `nextjs:` skills, a session in another folder doesn't.
  - opencode still lists the skills (in WSL, Step 3: opencode's config has only a Linux target).
- [x] **Step 3: WSL.** After the developer pushes and pulls in the WSL clone, the same sync (`~/.local/state/dotfiles/backup` for the undo) and Step 2's checks. 2026-12-11: the marketplace, settings, opencode's `skills` paths and the six installs passed; the first session (not signed in) wrote no install record, the next one did, with no fallback needed. Whether opencode lists the skills is unverified: opencode was signed out (see Addenda).
- [ ] **Step 4: Work laptop**, when it next syncs: Step 1 and Step 2.
- [ ] **Step 5:** Update the spec's Basis rows from Unverified to Verified, or record what was different and correct the spec and README.

### Task 4: Final review

- [x] **Step 1:** A subagent that hasn't seen the conversation reviews the branch against the spec's section, briefed with the Global Constraints. Check each finding; report the ones that hold with the fix.
- [x] **Step 2:** List what was deferred (this plan's Addenda, `TODO.md`'s opencode item) for the developer to decide on.

## Addenda

- **opencode** still loads every plugin's skills: in `TODO.md`, until the developer decides whether to remove it (2026-12-10).
- **opencode listing the skills after the move is unverified** (2026-12-11): its config in WSL has the new `claude/plugins/…` paths, but opencode was signed out, so it wasn't opened. Check it next time opencode is signed in, or drop the check if opencode is removed.
- **Untested README claims** (2026-12-11, from the final review), tried the same day in throwaway `CLAUDE_CONFIG_DIR`s (spec Basis): `"<plugin>@cmeeg": false` works. A collaborator's install fails until the marketplace is added on their machine; `claude plugin marketplace add` does that and leaves the committed settings unchanged, so the README's collaborator steps now start with it (decided 2026-12-11, replacing "start `claude` and trust the folder", which stays unverified in the spec's Basis).
- **The marketplace isn't on `main` yet:** the README's GitHub command follows `main`, which doesn't have `.claude-plugin/marketplace.json` until this branch is merged. Until then a shared project has to use `CMeeg/dotfiles#feature/windows`.

## Basis

The spec's Basis (plugins as a marketplace) covers the plan's claims. New here:

| Claim | Status | How |
|---|---|---|
| `local-plugins` and `CLAUDE_CODE_PLUGIN_DIRS` appear only in `.gitignore`, `AGENTS.md`, `claude/README.md`, `claude/settings.json`, `opencode/opencode.jsonc` and `tests/Manifest.Tests.ps1` outside records | Verified | searched the repo, excluding `docs/superpowers/` and `.superpowers/` |
| `pluginConfigs` keys `session-status`'s option by its id (`session-status@inline`) | Verified | `claude/settings.json:62-68`; no plugin code refers to its own id |
| All nine `plugin.json` files set `"version": "0.1.0"` | Verified | read each |
| The personal laptop's live `~/.claude/settings.json` is an ignored local change | Verified | Stage 3 plan, Task 15 Step 2 |
