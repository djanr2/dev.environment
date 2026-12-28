# Standard Dev Environment — Windows + WSL

## Structure

```
entorno-dev/
├── windows/
│   └── entorno.dsc.yaml      # Windows-side apps (VS Code, font, browsers)
├── wsl-nix/
│   ├── flake.nix               # Pins nixpkgs + home-manager
│   ├── flake.lock              # Locked versions of both inputs
│   ├── home.nix                # Full WSL toolchain, dotfiles, directory structure
│   ├── update.sh               # Updates a machine that already has the environment
│   ├── openclaw.template.json  # Initial OpenClaw config
│   └── openclaw-sync-host-ip.sh  # Keeps the Windows host IP current in OpenClaw
├── CLAUDE.md                 # Guidance for Claude Code
└── README.md
```

## What gets installed

### Windows (`entorno.dsc.yaml`)

| Tool | Description |
|---|---|
| Visual Studio Code | Main editor |
| JetBrains Mono Nerd Font | Terminal font (Starship prompt + Zellij icons) |
| Brave | Primary browser |
| Google Chrome | Secondary browser (testing/QA) |

### WSL — Nix Home Manager (`home.nix`)

**Editors and terminal**
- `helix` — modern terminal editor with built-in LSP and tree-sitter syntax highlighting (`hx`); no extra config needed
- `openssl` — OpenSSL 3.x (current supported LTS; used by other tools in the environment)
- `zellij` — terminal multiplexer

**Containers**
- `podman` + `podman-compose` — rootless Docker equivalent (runs directly in WSL2, no extra VM)

**Databases**
- `dbeaver-bin` — universal GUI client (via WSLg)
- `postgresql_16` — `psql` CLI client
- `pgcli` — interactive client with autocompletion and syntax highlighting

**Version control**
- `git` — configured in `home.nix`
- `gh` — GitHub CLI (sign in once per machine with `gh auth login`)

**Version managers**
- `mise` — Java and Node (defaults: Temurin 21, Node 24 and Python 3.13.7; per-project override via `.mise.toml`)
- `uv` — Python (version and virtual environment management)

**Local AI and CLI tools**
- `ollama` — local language models
- `@anthropic-ai/claude-code` *(npm)* — Claude Code CLI
- `opencode-ai` *(npm)* — OpenCode CLI
- `@openai/codex` *(npm)* — Codex CLI
- `openclaw` *(npm)* — OpenClaw personal agent and gateway
- `t3` *(npm)* — T3 Code CLI (web GUI for the agents above)
- `@github/copilot` *(npm)* — GitHub Copilot CLI

**Notes and documentation**
- `obsidian` — vault at `~/obsidian` (GUI via WSLg)

**Utilities**
- `ripgrep`, `fzf`, `fd` — fast search
- `jq` — JSON processing
- `httpie` — readable HTTP client (`http POST api.com/...`)
- `nmap` — network/port scanner
- `wget`, `unzip`, `coreutils`

**Shell and prompt**
- `fish` — default login shell (set automatically via `chsh` on first apply)
- `zsh` — also available as fallback
- `starship` — configurable prompt (integrated with fish)
- `atuin` — command history search (replaces Ctrl+R with a searchable, syncable history UI; integrated with fish)

**Directory structure created automatically**
```
~/projects/    # code
~/projects/working.trees/  # T3 Code worktrees, one folder per repo
~/obsidian/    # Obsidian vault
~/downloads/
~/cloude/      # mount point for rclone (Google Drive, Dropbox, etc.)
```

---

## Applying on Windows

First install WSL (requires admin PowerShell; reboot if prompted):

```powershell
wsl --install
```

Then apply the rest of the environment:

```powershell
winget configure --file windows\entorno.dsc.yaml --accept-configuration-agreements
```

## Applying on WSL (Ubuntu)

Each step ends with a **Check**. Don't continue until it gives the expected result.

### 0. Prerequisites

A new Ubuntu install does not include Nix. Install the tools needed to get it:

```bash
sudo apt update && sudo apt install -y curl git xz-utils openssh-client
```

WSL must be **2.5.1 or newer**: older versions use cgroups v1, which Podman 6 does not support. From PowerShell, run `wsl --update` and then `wsl --shutdown`.

**Check:**
```bash
stat -fc %T /sys/fs/cgroup                        # cgroup2fs
curl --version && git --version && xz --version   # each prints a version
ps -p 1 -o comm=                                   # systemd
whoami                                             # djanr2 (must match home.nix)
```

> If the second command does not print `systemd`, add the two lines `[boot]` and `systemd=true` to `/etc/wsl.conf`, then run `wsl --shutdown` from PowerShell. The multi-user Nix install needs it.

#### Create an SSH key and add it to GitHub

Do this before installing, so you can clone and push over SSH. Each machine gets its own key. **Never commit a private key or add one to `home.nix`.**

1. Generate the key. Press Enter to accept the default path, then choose a passphrase:
   ```bash
   ssh-keygen -t ed25519 -C "djanr2@hotmail.com"
   ```
2. Print the **public** key and copy the whole line:
   ```bash
   cat ~/.ssh/id_ed25519.pub
   ```
   To copy it straight to the Windows clipboard instead:
   ```bash
   clip.exe < ~/.ssh/id_ed25519.pub
   ```
3. On GitHub, open **Settings → SSH and GPG keys → New SSH key** (<https://github.com/settings/ssh/new>). Give it a title, keep the type **Authentication Key**, paste the line and save.

**Check:**
```bash
ssh -T git@github.com   # Hi <your user>! You've successfully authenticated...
```

The first connection asks you to confirm GitHub's host key. Compare the fingerprint with [GitHub's published ones](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints) before answering `yes`.

### 1. Install Nix

Skip this step if `nix --version` already works.

```bash
curl -L https://nixos.org/nix/install | sh -s -- --daemon
```

### 2. Load Nix into the current shell

The installer does not update the terminal you ran it from. Load Nix by hand this first time (bash or zsh):

```bash
. /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
```

Opening a new terminal does the same. If `nix` still fails, run `wsl --shutdown` from PowerShell and reopen your WSL terminal.

**Check:**
```bash
nix --version                    # nix (Nix) <version>
systemctl is-active nix-daemon.socket   # active
```

### 3. Enable flakes (one time only)

```bash
mkdir -p ~/.config/nix
echo "experimental-features = nix-command flakes" >> ~/.config/nix/nix.conf
```

**Check:**
```bash
nix config show experimental-features   # includes flakes and nix-command
```

### 4. Clone this repo and apply

```bash
git clone git@github.com:djanr2/dev.environment.git ~/dev.environment
nix run home-manager/release-26.11 -- switch --flake ~/dev.environment/wsl-nix#dev-environment
```

**Check:** the `switch` command ends without an `error:` line, and:

```bash
ls -d ~/projects ~/obsidian ~/downloads ~/cloude   # all four are listed
```

### 5. Restart WSL again

This picks up the new PATH and activates fish as the default shell. Run from PowerShell on Windows, then reopen your WSL terminal:

```powershell
wsl --shutdown
```

> **First restart only:** if `home-manager` is still not found after restarting, use `nix run` once more to apply the fish PATH fix:
> ```bash
> nix run home-manager/release-26.11 -- switch --flake ~/dev.environment/wsl-nix#dev-environment
> ```
> Then restart WSL again — from that point on `home-manager` will be available normally.

**Check:**
```bash
getent passwd $USER | cut -d: -f7          # path ending in /fish
home-manager --version                     # prints a version
mise current                               # java, node and python versions
command -v claude opencode codex openclaw t3 copilot agy   # seven paths
ssh-add -l                                 # lists your key
```

## Using T3 Code

T3 Code runs entirely inside WSL; no Windows app is needed. Run `t3` from your project directory: it starts the server and opens the web app. The agent CLIs must be signed in (`claude auth login`, `codex login`, `opencode auth login`, `copilot login`).

Every new T3 Code thread gets its own git worktree in `~/projects/working.trees/<repo>/<branch>-<hash>` (long branch names are truncated). `home-manager switch` sets this in `~/.t3/userdata/settings.json`, so changing either value in T3's settings lasts only until the next switch.

## SSH agent and keys

`home.nix` uses `keychain` to run a single `ssh-agent` and sets `AddKeysToAgent yes`. **No keys are stored in this repo**; create one as described in [the prerequisites](#create-an-ssh-key-and-add-it-to-github).

The first fish or zsh terminal after WSL starts asks for the passphrase of `~/.ssh/id_ed25519` and loads it; later terminals reuse it. Other keys are added the first time you use them. Loaded keys are held in memory, so after `wsl --shutdown` or a Windows reboot you are asked again.

> If `~/.ssh/config` already exists, Home Manager stops instead of overwriting it. Re-run the `switch` command with `-b backup` to rename the old file, then copy over any host entries you still need into `programs.ssh` in `home.nix`.

If you cloned this repo over HTTPS, switch its remote to SSH:

```bash
git -C ~/dev.environment remote set-url origin git@github.com:djanr2/dev.environment.git
```

Optional: keep your user services running when you have no open session:

```bash
sudo loginctl enable-linger $USER
```

> The configuration assumes the Linux user is `djanr2`. Create the WSL user with that name on the new machine.

## Updating another machine

For a machine that already has the environment applied.

1. **Update WSL first**, from PowerShell. This closes every WSL terminal:
   ```powershell
   wsl --shutdown
   wsl --update
   ```
2. Inside WSL, pull the repo and run the update script:
   ```bash
   git -C ~/dev.environment pull
   ~/dev.environment/wsl-nix/update.sh
   ```

Keep the `git pull` before the script: an older copy of `update.sh` does not check the cgroup version on its first run.

The script stops without applying if WSL still uses cgroups v1, stops the OpenClaw gateway during the switch and starts it again, asks for the `sudo` password if needed, and asks before restarting WSL.

> Pods created before updating WSL can fail with a `cgroup` error. Recreate them from the project directory with `podman-compose down` and `podman-compose up -d`. **Do not add `-v`**: it deletes the volumes, including database data.

## Keeping packages up to date

Run this to update all Nix inputs (nixpkgs, home-manager) to their latest versions:

```bash
nix flake update --flake ~/dev.environment/wsl-nix
```

Then re-apply to pick up the changes:

```bash
home-manager switch --flake ~/dev.environment/wsl-nix#dev-environment
```

## Important notes before applying as-is

- **Verify package names**: nixpkgs renames packages over time (e.g. `nerd-fonts.caskaydia-cove`, `dbeaver-bin`, `sublime4`). Before applying, run `nix search nixpkgs <package>` to confirm the exact name on your nixpkgs revision.
- **Claude Code, OpenCode, Codex CLI, OpenClaw, T3 Code, Copilot CLI**: installed via npm in the activation step because they aren't stably packaged in nixpkgs yet. If they become available as Nix packages, move them to `home.packages` for better reproducibility.
- **Cascadia Code Nerd Font**: install on both sides — Windows Terminal needs it for the Starship prompt and Zellij icons to render correctly.
- **Podman on WSL**: `podman machine init` does not apply on Linux (that's for macOS/Windows only); on WSL, Podman runs directly, rootless, with no extra VM.
- **Git mergetool/difftool**: configured to use VS Code (`code --wait`) for both merge and diff, since no dedicated tool is installed.
- **`~/cloude`**: created empty as a single cloud connectivity mount point. Add subdirectories (`google/`, `dropbox/`, etc.) manually as needed. The recommended tool for syncing is **rclone** (supports Google Drive, Dropbox, and dozens of other providers, and runs well inside WSL).
- **SQL terminal access**: `postgresql_16` provides the `psql` client and `pgcli` adds interactive autocompletion — both complement DBeaver. The `postgresql_16` package includes the server binary but no service is started automatically.
- **Obsidian on WSL**: runs via WSLg (native GUI support in WSL2, included in Windows 11). Keep the vault inside the Linux filesystem (`~/obsidian`) — accessing it via `/mnt/c/...` is significantly slower for small-file I/O, which is exactly Obsidian's usage pattern. If you also run Obsidian on the Windows side, only open the vault from one side at a time to avoid write conflicts.

## Adding a new WSL tool

**1. Find the exact package name:**
```bash
nix search nixpkgs <package-name>
```

**2. Edit `wsl-nix/home.nix`** and add the package to the `home.packages` list:
```nix
home.packages = with pkgs; [
  ...
  your-package   # add it here
];
```

**3. Apply the change:**
```bash
home-manager switch --flake ~/dev.environment/wsl-nix#dev-environment
```

**4. Commit and push so other machines stay in sync:**
```bash
git add . && git commit -m "add <package>" && git push
```

**5. On other machines:**
```bash
git pull && home-manager switch --flake ~/dev.environment/wsl-nix#dev-environment
```
