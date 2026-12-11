# Claude

## Claude Code

[Claude Code](https://code.claude.com/docs/en/quickstart) is Anthropic's terminal-based AI coding agent.

### Linux / WSL

* Install (native install — recommended)
  * `curl -fsSL https://claude.ai/install.sh | bash`
  * `reload` - reload bash (using alias)
  * `claude --version` - verify the install
* Run `claude` and follow the prompts to sign in

### Windows

`install.ps1` does these steps, except signing in (see [windows/README.md](../windows/README.md#automated-setup)); by hand:

* Install [Git for Windows](https://git-scm.com/downloads/win) first (recommended), as [windows/README.md](../windows/README.md#git-and-the-dotfiles-repo) describes
  * With it, Claude Code can use its Bash tool. Without it, Claude Code falls back to PowerShell.
* Install Claude Code (PowerShell, not admin)
  * `irm https://claude.ai/install.ps1 | iex`
  * If the installer warns that `%USERPROFILE%\.local\bin` isn't on your `PATH`, add it to your user `PATH` (Settings → System → About → Advanced system settings → Environment Variables)
  * Open a new terminal and run `claude --version` to verify
* Install Python and make sure `python` is on `PATH` (see [Tips](#tips))
  * With uv, as [windows/README.md](../windows/README.md#node-python-and-other-runtimes) describes
* Run `claude` from a project folder and follow the prompts to sign in
* Run `claude doctor` to check the install

#### Windows and WSL side by side

The Windows install runs side by side with the WSL one. They don't clash because each keeps everything in its own home directory:

| | WSL | Windows |
|---|---|---|
| Binary | `~/.local/bin/claude` | `%USERPROFILE%\.local\bin\claude.exe` |
| Settings, skills, plugins, sessions | `~/.claude/` | `%USERPROFILE%\.claude\` |
| Login + user-scope MCP servers | `~/.claude.json` | `%USERPROFILE%\.claude.json` |

Ground rules for keeping them separate:

* Use each install for files on its own filesystem. Don't run Windows Claude against `\\wsl$\...` paths, or WSL Claude against `/mnt/c/...`. Access across the boundary is slow, and git and line endings tend to misbehave.
* Don't share one config directory between them. Don't symlink `%USERPROFILE%\.claude` into WSL, and don't point `CLAUDE_CONFIG_DIR` at the other side. Sessions, plugin caches and credentials use OS-specific paths and get corrupted if both installs write to them.
* Each install auto-updates on its own and needs its own sign-in. Sync applies the same `settings.json` to both, including which plugins are turned on.
* VS Code picks the install that matches the window: a Remote-WSL window uses the WSL install, and a local window uses the Windows one.
* WSL appends the Windows `PATH`, so `claude.exe` is visible from WSL, but bash only matches the exact name `claude`. Typing `claude` in WSL still runs the Linux binary, which you can confirm with `which -a claude`.

### Settings

Sync applies `settings.json` and `CLAUDE.md` on Windows as on Linux (see [Dotfiles](#dotfiles)), so there's nothing to copy by hand.

* The Windows clone of the dotfiles repo is at `%USERPROFILE%\.dotfiles`, so `~/.dotfiles` is the same path on both. It's a separate clone from WSL's: work on Windows from this one, not from the WSL copy through `\\wsl.localhost\<distro>\...`.
* Hooks stay out of the repo, as they run OS-specific commands. The `SessionStart` hook comes from [herdr](https://herdr.dev): `herdr integration install claude`, which the setup actions run when the hook is missing, adds one that suits the OS (a bash script in WSL, a PowerShell script on Windows).
* Skills need no copying: they're all in my plugins, which Claude Code loads from the repo clone as the `cmeeg` marketplace, so `git pull` picks up changes. The repo's `settings.json` declares the marketplace as a folder at `@DOTFILES@`, which sync fills in on each OS (with forward slashes on Windows, e.g. `C:/Users/<user>/.dotfiles`).
* Then follow the [Theme](#theme), [Config](#config), [Plugins](#plugins) and [My plugins](#my-plugins) steps below, the same as on Linux.

### Dotfiles

`claude/settings.json` and `claude/CLAUDE.md` are copied to `~/.claude/` by `sync.ps1` (they're listed in `dotfiles.json`), which `install.ps1` and `update.ps1` run:

* Claude Code rewrites `~/.claude/settings.json` when you change settings or install plugins. The next `pwsh ./sync.ps1` shows the change and offers to copy it back into the repo (see [Syncing dotfiles](../linux/README.md#syncing-dotfiles)).
* herdr's `SessionStart` hook and GitKraken's marketplace and plugin entries are written into the live file by those tools, so they aren't in the repo and show up as local changes on every sync. Answer `i` at sync's prompt to ignore them until the file changes, or discard them from the repo after copying back. The installer's setup actions run `herdr integration install claude` when the hook is missing.

### Global instructions

`claude/CLAUDE.md` is copied to `~/.claude/CLAUDE.md` by sync: my working preferences for every repository (git, processes, scope and follow-ups, writing code, verifying, communicating, secrets), which a repository's own `AGENTS.md` or `CLAUDE.md` adds to. opencode reads it too when it has no `~/.config/opencode/AGENTS.md`.

### Secrets

`permissions.deny` in `settings.json` stops Claude Code reading files that hold secrets in any project:

* `.env.local` and `.env.*.local`
* `.secrets`, and `~/.secrets.ps1` (its Windows PowerShell counterpart)
* `local.settings.json`
* keys and certificates (`*.pem`, `*.key`, `*.pfx`, `*.p12`, `~/.ssh/id_*`)
* the credential files in the home folder (`.netrc`, `.git-credentials`, `.pgpass`, AWS, Docker, GitHub CLI, Claude Code's own)

The rules cover the Read and Grep tools and Bash commands that name the file (`cat`, `head`, `grep`), subagents included; checking a variable is set (`[ -n "$(grep '^NAME=' .env.local)" ] && echo set`) still works.

They don't cover a script that opens the file itself (e.g. `node -e "…readFileSync('.env.local')"`), which only [sandboxing](https://code.claude.com/docs/en/sandboxing) would.

A committed `.env` stays readable, so a project that keeps secrets in an uncommitted `.env` or `.env.production` needs its own rule in its `.claude/settings.local.json`.

### Theme

* Install [Dracula theme](https://github.com/matcra587/claude-themes)
* Restart Claude Code
* Select Dracula `/theme`

### Config

These are config settings I have changed from the default:


```jsonc
{
  "permissions": {
    "defaultMode": "auto" // This is Claude's recommendation and does seem to work well
  },
  "respectGitignore": false, // It's sometimes useful to be able to reference gitignored files
  "awaySummaryEnabled": false, // The recaps seemed too eager to display for me and you can always ask for a `/recap`
  "askUserQuestionTimeout": "never", // If a question is asked then I want to see it!
  "feedbackDrafts": "quiet", // The feedback "notice" can get in the way so this shows there is feedback to give in the footer instead that you can access with `/feedback`
  "extraKnownMarketplaces": {
    "cmeeg": {
      "source": { "source": "directory", "path": "@DOTFILES@" } // My plugins, read in place from this repo; sync fills in the clone's path
    }
  }
}
```

### Plugins

Some plugins are project specific, but these are worth installing at user scope:

* [Chrome DevTools MCP](https://claude.com/marketplace/plugins/chrome-devtools-mcp)
* [Context7](https://claude.com/marketplace/connectors/context7)
* [Superpowers](https://claude.com/marketplace/plugins/superpowers)

If Context7 has been added to your claude.ai account, Claude Code installs it for you and `/plugin` shows it as `synced`. In that case you don't need to install it again.

### Skills

My skills are all in [my plugins](#my-plugins), grouped by when I'd reach for them. To add one, create `claude/plugins/<plugin>/skills/<name>/SKILL.md`.

A new plugin also needs:

* an entry in `.claude-plugin/marketplace.json` (`{ "name": "<plugin>", "source": "./claude/plugins/<plugin>" }`): Claude Code can't load a plugin the marketplace doesn't list, and `tests/Plugins.Tests.ps1` fails until it's there
* a decision on whether it's on everywhere: if so, add `"<plugin>@cmeeg": true` to `enabledPlugins` in `claude/settings.json`
* its `skills/` folder in `skills` in `opencode/opencode.jsonc`, written as `@DOTFILES@/claude/plugins/<plugin>/skills`

`~/.claude/skills/synced/` holds skills Claude Code syncs down from claude.ai; it's managed by Claude Code and isn't in the repo.

### My plugins

My own plugins live in `claude/plugins/<name>/`, each grouping related skills, hooks and mods (a mod is a plugin that changes Claude Code's interface, e.g. the status line, footer or panels). The repo is a marketplace named `cmeeg`: `.claude-plugin/marketplace.json` lists every plugin, so each one's id is `<plugin>@cmeeg` (e.g. `nextjs@cmeeg`), and Claude Code calls its skills `<plugin>:<skill>` (e.g. `workflow:implement-plan`).

`claude/settings.json` declares the marketplace as a folder (`extraKnownMarketplaces.cmeeg`, at `@DOTFILES@`; sync writes the clone's real path). Claude Code reads a folder marketplace's plugins in place, so edits land in the repo with no copying, and the manifest (`dotfiles.json`) doesn't list the folder.

Which plugins are on:

* **Everywhere:** `workflow`, `writing`, `engineering`, `herdr`, `session-status` and `dev-proxy`, turned on in `enabledPlugins` in `claude/settings.json`. Claude Code installs them at the first session after sync, with no install command (if one is missing, `claude plugin install <plugin>@cmeeg` installs it).
* **Per project:** `typescript`, `nextjs` and `aspire` only apply to some projects. Each loaded skill's description is in every session's context, and a skill can trigger where it doesn't belong, so they're off unless a project turns them on.

To turn a plugin on in a project just for yourself, run `claude plugin install <plugin>@cmeeg --scope local` in it, which writes to the project's `.claude/settings.local.json`. To turn an everywhere plugin off in a project, add `"<plugin>@cmeeg": false` to `enabledPlugins` in the project's `.claude/settings.local.json`.

Working on a plugin:

* Edits take effect at the next session, or straight away with `/reload-plugins`.
* On my machines the folder declaration wins over a project's GitHub one (see [Using these plugins in a shared project](#using-these-plugins-in-a-shared-project)), so every project, shared or not, uses the working copy.
* `claude --plugin-dir <path>` loads a working copy of one plugin for one session, in place of the installed one.
* To see what others get, run Claude Code with `CLAUDE_CONFIG_DIR` set to a throwaway folder.

When Claude Code loads a plugin with a hooks module (e.g. a mod), it writes generated type files into the plugin's `.claude-plugin/types/`; that folder ignores itself in git.

### Using these plugins in a shared project

Anyone can use these plugins in a project from GitHub. The marketplace follows `main` and has no version numbers: each commit is a new version.

Whoever sets up the project runs these in it, then commits `.claude/settings.json`:

* `claude plugin marketplace add CMeeg/dotfiles --sparse .claude-plugin claude/plugins --scope project`: declares the marketplace in the project's settings. `--sparse` is recommended but not required: it limits each machine's clone to the marketplace file, the plugins and the repo root's files, rather than the whole repo
* `claude plugin install <plugin>@cmeeg --scope project` for each plugin the project uses

Each collaborator, once per clone:

1. Runs the same `claude plugin marketplace add CMeeg/dotfiles --sparse .claude-plugin claude/plugins --scope project`, which adds the marketplace on their machine and leaves the project's settings unchanged. Installing fails until it has.
2. Runs `claude plugin install <plugin>@cmeeg --scope project` for each plugin the project uses, or installs them from `/plugin`. A plugin turned on only in the project's settings doesn't load on a machine until it's installed there.

To pick up new commits, run `claude plugin marketplace update cmeeg` then `claude plugin update <plugin>@cmeeg`; a new session alone doesn't.

`claude plugin marketplace remove cmeeg` deletes the marketplace's declaration from the project's committed `.claude/settings.json` and uninstalls its plugins, so commit that change only if the project is meant to stop using them.

### Status line

The status line is split between two places:

* `statusLine` in `settings.json` prints the folder and git branch in the row above the prompt footer. It runs in bash and needs `jq` on the `PATH` (on Windows, Git Bash and `winget install jqlang.jq`).
* The `session-status` plugin replaces the footer's hint line with the context window as a bar, the 5-hour and weekly subscription usage, and the model and effort. `[+]` beside the bar shows the bar's colour key and `[-]` hides it again. Its `display` and `rotateSeconds` options are in `/config`, as `pluginConfigs` in `settings.json`. It adapts [Context Bar](https://statuslin.es/mods/context-bar) and [Sub Meter](https://statuslin.es/mods/sub-meter), both MIT licensed.

### Tips

* `claude update` - apply an update immediately (reports the version change, or that you're already up to date)
  * Native installations also auto-update in the background, so `claude update` is only needed to update without waiting for the next background check
* Claude likes to use `python` when doing tasks like modifying files so it's worth making sure that is installed and on path
