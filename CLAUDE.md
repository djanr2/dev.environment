# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

Declarative dev environment for Windows + WSL. Two independent layers that are applied separately:

- **`windows/entorno.dsc.yaml`** — WinGet DSC manifest (VS Code, fonts, browsers, WSL bootstrap)
- **`wsl-nix/`** — Nix Home Manager config (entire WSL toolchain, dotfiles, shell, directory structure)

## Applying changes

**Windows layer:**
```powershell
winget configure --file windows\entorno.dsc.yaml --accept-configuration-agreements
```

**WSL layer (first time):** follow "Applying on WSL (Ubuntu)" in `README.md`.

**WSL layer (subsequent):**
```bash
home-manager switch --flake ~/dev.environment/wsl-nix#dev-environment
```

## Updating another machine

On a machine that already has the environment, run inside WSL:

```bash
~/dev.environment/wsl-nix/update.sh
```

The script:
1. Pulls the repo (`git pull --ff-only`; it stops if local commits have diverged), then restarts itself if anything changed. It stops without applying if WSL still uses cgroups v1 (fix: `wsl --update` and `wsl --shutdown` from PowerShell)
2. Stops the OpenClaw gateway if it is running, and starts it again afterwards, even if a step fails
3. Runs `home-manager switch` (may ask for the `sudo` password)
4. Asks before running `wsl --shutdown`, which closes every WSL terminal and process

Run it from an interactive terminal. The first time on a machine that does not have the script yet, run `git -C ~/dev.environment pull` once to get it.

## Architecture

`wsl-nix/flake.nix` pins `nixpkgs/nixos-26.11` and `home-manager` (plus `nixos-unstable`, used only for Starship), and exports one Home Manager configuration named `dev-environment`. `wsl-nix/home.nix` is the single source of truth for everything inside WSL: packages, directory scaffolding, Git config, shell, prompt, terminal multiplexer, SSH (`keychain`), OpenClaw, and activation scripts that install the AI CLI tools (Claude Code, OpenCode, Codex, OpenClaw, T3 Code, Copilot CLI via npm; Antigravity via its official installer).

## User and identity

The Linux user is `djanr2` (`home.username` and `home.homeDirectory` in `home.nix`), and the Git identity is set there too. Create the WSL user with that name on a new machine.

## Adding a new WSL tool

1. Add the package to `home.packages` in `wsl-nix/home.nix`
2. Run `home-manager switch --flake ~/dev.environment/wsl-nix#dev-environment` inside WSL
3. Commit and push; run `wsl-nix/update.sh` on other machines

Before adding, verify the exact package name with:
```bash
nix search nixpkgs <package>
```

## Key notes

- **nixpkgs channel**: pinned to `nixos-26.11` — package names may differ on other channels
- **AI CLI tools** (Claude Code, OpenCode, Codex, OpenClaw, T3 Code, Copilot CLI) are installed via npm activation, not as Nix packages, because they aren't stably packaged yet; they land in `~/.npm-global/bin`
- **mise** manages Java (Temurin 21), Node 24 and Python 3.13.7 globally; per-project overrides go in `.mise.toml`
- **Podman** 6 needs cgroups v2, so WSL must be 2.5.1 or newer. It runs rootless directly in WSL2 — no `podman machine init` needed (that's macOS/Windows only)
- **`~/cloude/`** is a placeholder mount point for cloud storage (rclone); subdirectories are added manually
