# nix-config

Nix-managed personal environment for **macOS** (nix-darwin + Home Manager) and **Linux** (Home Manager only). One command sets up a new machine: terminal, editor, ssh hosts and the Claude orchestrator setup.

This repo is private. It may hold ZeroTier IPs and SSH **public** keys. It never holds SSH private keys, tokens, `.env` files, passwords or the ZeroTier API credentials.

---

## One-command install

On a new machine (SSH to GitHub is not set up yet, so clone over https the first time):

```bash
git clone https://github.com/BrianAllenGit/nix-config.git ~/Code/nix-config
~/Code/nix-config/bootstrap.sh
```

Once the machine has an SSH key on GitHub, the SSH form works too: `git clone git@github.com:BrianAllenGit/nix-config.git ~/Code/nix-config`.

`bootstrap.sh` runs six stages. Each is safe to repeat and prints `ok`, `skip` or `done`:

| # | Stage | What it does |
|---|---|---|
| 1 | detect OS | Darwin picks `.#mac`, Linux picks `.#brian@linux-pc` |
| 2 | nix | If Nix is missing it asks "Install Nix? This changes the OS. [y/N]". No terminal and no `--yes` means it stops and changes nothing |
| 3 | ssh key | Makes `~/.ssh/id_ed25519` if missing (ssh-keygen asks for a passphrase) and prints the public half |
| 4 | vault | Clones the vault to `~/.claude/vault` once GitHub SSH works. If not, it prints the one step and continues |
| 5 | apply | Prints the exact switch command and asks before running it (unless `--yes`). Skips when the machine already runs this exact config. Then links Claude files from the vault |
| 6 | summary | Lists what changed. A second run prints "nothing changed" |

Flags:

- `--yes` answers yes to the Nix install and switch prompts. It never sets an empty SSH passphrase
- `--empty-passphrase` makes the SSH key with an empty passphrase (only when you really want that; without it ssh-keygen asks)
- `--dry-run` prints the stages and changes nothing
- `--merge-claude-settings` adds the vault SessionStart hook to an existing `~/.claude/settings.json` (backup first)

Environment overrides: `BOOTSTRAP_HOST` (a name from `hosts.nix`), `BOOTSTRAP_NIX_INSTALL_CMD`, `BOOTSTRAP_VAULT_REPO`.

### After the first run: one SSH key add

1. Copy the public key the script printed (`~/.ssh/id_ed25519.pub`).
2. Add it at github.com/settings/keys.
3. Run `~/Code/nix-config/bootstrap.sh` again. The vault clones and the Claude links appear.
4. Optional, so every other machine trusts this one: save the key line as `pubkeys/<host>.pub` in this repo and commit it.

---

## Hosts table

`hosts.nix` has one entry per machine: `system`, `user`, `home`, `zt` (ZeroTier IP) and `kind` (`darwin` or `linux`). It feeds the usernames, the ssh `Host` entries and the Linux/Mac outputs.

Add a machine:

1. Add a row to `hosts.nix`. A Linux row creates the output `<user>@<name>` automatically.
2. Save its public key as `pubkeys/<name>.pub`.
3. Fill in its ZeroTier IP in `zt`. While `zt` starts with `TODO`, the machine is left out of ssh config.
4. Run `BOOTSTRAP_HOST=<name> ./bootstrap.sh` on it.

Placeholders to fill in before first real use: the `zt` values in `hosts.nix`, the keys in `pubkeys/`, and `zerotier/flow-rules.txt` (see `zerotier/README.md`).

---

## SSH keys and vssh

### What `vssh` does today

`vssh` is a zsh function defined in `home.nix` for the **Mac only** (guarded by `isDarwin`). It does five things:

1. Starts the Proton Pass SSH agent in the background (`pass-cli ssh-agent start`).
2. Loads your keys from the Proton Pass vault into it (`pass-cli ssh-agent load`). If that fails it runs `pass-cli login` and retries.
3. Runs `ssh "$@"`.
4. Stops the agent when ssh exits (`pass-cli ssh-agent stop`).

The Mac's zsh also exports `SSH_AUTH_SOCK=$HOME/.ssh/proton-pass-agent.sock`, so plain `ssh` talks to that socket when the agent is running. When it is not running, ssh ignores a missing socket and uses key files. The `ssh` module here sets no `IdentityAgent`, so it does not fight the agent. On Linux, `vssh` and the socket are skipped.

### (a) Recommended: one key per machine

1. `bootstrap.sh` makes `~/.ssh/id_ed25519` on each machine. The private half never leaves it.
2. Add the public half (`~/.ssh/id_ed25519.pub`) in three places:
   - this repo, as `pubkeys/<host>.pub`, so every machine's `authorized_keys` trusts it (home-manager appends the lines, never replaces the file)
   - github.com/settings/keys
   - each server you log in to (`ssh-copy-id user@server`, or append the line to `~/.ssh/authorized_keys` there)
3. Lose a laptop: remove that one public key from the repo, GitHub and the servers. Nothing else changes.

### (b) Optional: the Proton Pass SSH agent (what `vssh` uses)

Use this when you want keys to live in Proton Pass instead of on disk. Mac only as wired today.

1. Install the Proton Pass CLI so `pass-cli` is on your PATH (see Proton's docs for the installer).
2. Run `pass-cli login` once.
3. Store each SSH key as an SSH key item in Proton Pass.
4. Connect with `vssh user@host` instead of `ssh user@host`. It starts the agent, loads the keys, connects, then stops the agent.
5. To keep the agent running for several connections, run `pass-cli ssh-agent start` and `pass-cli ssh-agent load` yourself, use plain `ssh`, and run `pass-cli ssh-agent stop` when done.

The exact `pass-cli` subcommands above are the ones `vssh` calls today. Anything beyond them, check `pass-cli --help`.

### (c) Why not copy private keys out of Proton Drive onto every machine

- Every copy is a place the key can leak: a stolen laptop, a backup, a synced folder, a shell history.
- You cannot tell which copy leaked. Losing one laptop means rotating that key everywhere it is trusted: every server, GitHub, every `authorized_keys`. That is the whole fleet, not one machine.
- With one key per machine the blast radius is one machine, and revoking is deleting one line.
- Proton Pass already solves the "keys live somewhere safe" problem without files on disk, which is what (b) is for.

---

## ZeroTier

Flow rules live in ZeroTier Central. `zerotier/flow-rules.txt` is the repo copy for review and recovery, and `zerotier/README.md` says how to paste it into Central. The network ID may be in the repo. The API token never is.

---

## Claude setup

`modules/claude.nix` is deliberately thin. The vault (`~/.claude/vault`) owns the content. This repo only links it:

- `~/.claude/CLAUDE.md` links to `~/.claude/vault/claude/CLAUDE.md`
- `~/.claude/skills/{spec-then-plan,execute-plan,future,infodump}` link to `~/.claude/vault/skills/<name>`
- `~/.claude/hooks/vault-check.sh` and `~/.claude/settings.base.json` are installed (they are ours and always refreshed)

Never-overwrite rules:

- An existing `~/.claude/settings.json` is never touched. If it is missing, the base is copied to it. If it exists, run `bootstrap.sh --merge-claude-settings` to add only the hook; it saves `settings.json.bak-<timestamp>` first and refuses if the backup fails.
- An existing `CLAUDE.md` or skill link that is a real file or a different link is moved to `<name>.bak-<timestamp>`, then linked. Nothing is deleted.
- Links are only made once the vault is cloned, so a missing vault never moves a real file aside.
- `settings.local.json`, `agents/`, credentials, history and projects are never linked or copied.

The SessionStart hook is silent when the vault exists. When it does not, Claude is told to ask you to run `bootstrap.sh`.

---

## Never in this repo

SSH private keys, tokens, `.env` files, passwords, the ZeroTier API token, `~/.claude/settings.local.json`, `~/.claude/.credentials.json`, history, and the private nested `life/` repo. `scripts/secret-scan.sh` checks for these. `scripts/stale-grep.sh` checks for old names.

---

## Files

| File | Role |
|------|------|
| `bootstrap.sh` | The one command |
| `hosts.nix` | The hosts table |
| `flake.nix` | `.#mac`, `.#brian@linux-pc` (one output per Linux host), and `checks` |
| `darwin.nix` | macOS system packages, Homebrew casks (WezTerm), Nix Apps sync |
| `home.nix` | Shared user environment: zsh, tmux, WezTerm, packages |
| `modules/vim.nix` | vim, plugins, fzf, ripgrep; config in `config/vimrc` |
| `modules/ssh.nix`, `lib/sshBlocks.nix` | ssh `Host` entries and `authorized_keys` from the table and `pubkeys/` |
| `modules/claude.nix`, `claude/` | Links from the vault, settings base, SessionStart hook |
| `zerotier/` | Flow rules copy and README |
| `scripts/`, `tests/` | Secret scan, stale grep, shell tests |
| `wezterm.lua` | Full WezTerm config (theme, keys, wallpapers) |

Run the checks locally with `nix flake check`, `bash tests/claude-module.sh` and `bash tests/bootstrap-dryrun.sh`.

---

## macOS (Apple Silicon)

`bootstrap.sh` runs `sudo darwin-rebuild switch --flake .#mac` for you. To do it by hand from the repo root:

```bash
sudo darwin-rebuild switch --flake .#mac
```

After that, the zsh alias works from this directory:

```bash
rebuild-env
# same as: sudo darwin-rebuild switch --flake .#mac
```

What it does:

- Builds the nix-darwin system (`darwin.nix`)
- Runs Home Manager for the Mac user from `hosts.nix` (`home.nix`)
- Ensures Homebrew cask **wezterm** is installed (signed, `/Applications/WezTerm.app`)
- Symlinks WezTerm config + wallpapers into `~/.config/wezterm/`

Launch the Brew app (`/Applications/WezTerm.app`), not an old copy under `~/Applications/Nix Apps`.

`darwin-rebuild` needs `sudo`: nix-darwin activates the whole system and runs `brew bundle` for the listed casks as root. The Homebrew cleanup option stays off, so other Homebrew packages are left alone.

Optional Mac extras (not Nix): Homebrew (PATH wired in zsh if present), nvm (sourced, not installed), Proton Pass CLI (used by `vssh`).

---

## Linux

There is no nix-darwin on Linux. Only Home Manager applies `home.nix`, with no sudo. `bootstrap.sh` builds `homeConfigurations."brian@linux-pc"` and switches to it with the home-manager pinned in `flake.lock`. By hand:

```bash
cd ~/Code/nix-config
nix run .#home-manager -- switch --flake .#brian@linux-pc
```

The output name is `<user>@<host>` from `hosts.nix`, and the login user on the machine must match that row. For another username or an ARM machine, add a row to `hosts.nix` instead of editing the flake.

Notes:

- `bootstrap.sh` switches with `-b bak`: an existing file that Home Manager wants (for example `~/.ssh/config`) is moved to `<name>.bak`, never overwritten. If a `.bak` already exists, move it away and re-run.
- Flakes are enabled for the bootstrap run only (`NIX_CONFIG`, nothing written). The Determinate installer enables them permanently; the upstream installer does not, so add `experimental-features = nix-command flakes` to `~/.config/nix/nix.conf` to use `nix flake` by hand.
- Proton Pass, `vssh` and the Homebrew PATH are skipped on Linux (`isDarwin` guards).
- WezTerm comes from nixpkgs via `programs.wezterm`. If it shows GL errors on Ubuntu, install the official apt or flatpak build and set `programs.wezterm.enable = false` for that host.
- Make zsh your login shell if it is not already: `chsh -s "$(which zsh)"`. After Home Manager runs, zsh may live under `~/.nix-profile/bin/zsh`.
- The `rebuild-env` alias targets the Mac only. On Linux run the `home-manager switch` command above.

---

## WezTerm

Config file in the repo: `wezterm.lua`  
Installed path: `~/.config/wezterm/wezterm.lua`

Theme is **Catppuccin Macchiato** (dark only). Default font is WezTerm’s built-in; no Nerd Font required yet.

### Keybindings

| Keys | Action |
|------|--------|
| `Ctrl+a` then `t` | tmux session picker |
| `Cmd+Shift+t` | Same picker |
| `Ctrl+a` then `n` | New tmux session by name |
| `Cmd+p` | Command palette |
| `Cmd+e` | Rename WezTerm tab |
| `Ctrl+Alt+b` / `Ctrl+Alt+n` | Cycle wallpaper / folder |
| `Ctrl+[` `]` `{` `}` / `Ctrl+o` | Opacity / tint / transparency |

**Inside a tmux epic tab** (prefix `Ctrl+b`, then the key):

| Keys | Action |
|------|--------|
| `Ctrl+b` then `c` | New tmux window (story) |
| `Ctrl+b` then `,` | Rename window |
| `Ctrl+b` then `%` / `"` | Split pane left-right / top-bottom |
| `Ctrl+b` then `n` / `p` | Next / previous window |
| `Ctrl+b` then `x` | Close pane |

Do **not** use old WezTerm `Ctrl+a` `\|` / `=` for splits inside an epic - those were WezTerm panes (outside tmux) and are removed so they don’t confuse things.

### Notifications

- Background WezTerm tab gets output → macOS toast + `•` on the tab (allow WezTerm in **System Settings → Notifications** if nothing appears)
- `printf '\a'` still fires a toast (BEL)
- Claude/Pi do **not** auto-notify unless they print BEL or you’re watching another WezTerm tab while they write output

### Persistence

Closing WezTerm drops GUI tabs. **tmux sessions can still be alive** - reopen WezTerm → picker → attach the same name. Pane layouts inside tmux survive that; WezTerm-only splits did not (and shouldn’t be used). Full reboot restore needs tmux-resurrect (not wired yet).

### Wallpapers

Images live in the **repo** under `wallpaper/` and are synced by Home Manager to `~/.config/wezterm/wallpaper`.

```text
wallpaper/                 # commit these
  nature/
    lake.jpg
    forest.png
  abstract/
    grid.webp
```

After `darwin-rebuild` / `home-manager switch`, WezTerm reads them from:

```text
~/.config/wezterm/wallpaper/<folder>/<image>
```

- Put images in **subfolders** (category = folder name).
- `Ctrl+n` cycles folders; `Ctrl+b` cycles images in the current folder.
- Empty dir is fine - solid theme background until you add images.
- Keep files reasonable for GitHub (large binaries = slow clones; Git LFS if needed later).

### Background overlay (the tint on top of images)

In `wezterm.lua`, near the top:

| Knob | Default | What it does |
|------|---------|--------------|
| `THEME.overlay` | `#0f172a` | Color of the tint layer over the wallpaper |
| `DEFAULT_OVERLAY_OPACITY` | `0.95` | How strong that tint is (`0` = invisible, `1` = solid) |
| `DEFAULT_BACKGROUND_OPACITY` | `0.95` | Opacity of the **image** layer (also adjusted live with `Ctrl+[` / `]`) |

`0.95` overlay is very heavy - drop it (e.g. `0.4`–`0.6`) if you want the picture to show through more.

---

## Day-to-day workflow

1. Edit files in `~/Code/nix-config`
2. Rebuild:
   - **Mac:** `rebuild-env` or `sudo darwin-rebuild switch --flake .#mac`
   - **Linux:** `home-manager switch --flake .#brian@linux-pc`
3. Restart WezTerm (or reload config) if you changed `wezterm.lua`

Useful aliases from `home.nix`:

| Alias | Command |
|-------|---------|
| `ll` | `ls -la` |
| `gs` | `git status` |
| `rebuild-env` | Darwin rebuild (Mac only) |

---

## Troubleshooting

**Flakes disabled**

```bash
echo "experimental-features = nix-command flakes" >> ~/.config/nix/nix.conf
```

**WezTerm still on old config**

Confirm the symlink:

```bash
ls -l ~/.config/wezterm/wezterm.lua
```

It should point into this repo. Fully quit WezTerm and reopen.

**Wrong architecture on Linux**

In `flake.nix`, change `x86_64-linux` to `aarch64-linux` (or add a second `homeConfigurations` attribute).

**Username mismatch**

Update `home.username`, `home.homeDirectory`, Darwin `users.users.*`, and the flake `home-manager.users.*` / `homeConfigurations` name to match the machine login.
