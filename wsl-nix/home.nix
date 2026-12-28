{ pkgs, pkgs-unstable, lib, ... }:
{
  home.stateVersion = "24.11";
  home.username = "djanr2";
  home.homeDirectory = "/home/djanr2";

  # ---------------------------------------------------------------
  # Paquetes base del ambiente
  # ---------------------------------------------------------------
  home.packages = with pkgs; [
    # --- Editor ligero ---
    helix       # editor moderno en terminal: LSP + treesitter incluidos, sin configuración extra
    openssl     # OpenSSL 3.x (versión activa con soporte de seguridad)

    # --- Terminal / multiplexor ---
    zellij

    # --- Contenedores ---
    podman
    podman-compose

    # --- Base de datos ---
    dbeaver-bin
    postgresql_16              # incluye el cliente `psql`
    pgcli                       # cliente interactivo con autocompletado

    # --- Control de versiones ---
    git
    home-manager
    gh                          # GitHub CLI (autenticar con `gh auth login`)

    # --- Gestores de versión ---
    mise                      # Java, Node (y otros)
    uv                         # Python

    # --- Navegadores ---
    firefox

    # --- IA local ---
    ollama

    # --- Documentación ---
    obsidian                    # gestiona los .md directamente desde Linux (vault en ~/obsidian)

    # --- Utilidades generales ---
    ripgrep
    fzf
    fd
    nmap                          # scanner de puertos / descubrimiento de red
    jq
    httpie                      # cliente HTTP legible: http POST api.com/users name=Juan
    unzip
    wget
    coreutils
    gawk                        # requerido por mise para instalar Python (python-build)
  ];

  # ---------------------------------------------------------------
  # Estructura de directorios base
  # ---------------------------------------------------------------
  home.file."projects/.keep".text = "";
  # Worktrees de T3 Code: working.trees/<repo>/<rama>-<hash>
  home.file."projects/working.trees/.keep".text = "";
  home.file."obsidian/.keep".text = "";
  home.file."downloads/.keep".text = "";

  # Punto único de montaje/enlace para conectividad con la nube
  # (subcarpetas como google/, dropbox/, etc. se agregan manualmente al usarlas)
  home.file."cloude/.keep".text = "";

  # Register fish in /etc/shells and set it as the login shell
  home.activation.setFishAsDefaultShell = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    FISH="${pkgs.fish}/bin/fish"
    if ! /usr/bin/grep -qF "$FISH" /etc/shells 2>/dev/null; then
      echo "$FISH" | /usr/bin/sudo /usr/bin/tee -a /etc/shells >/dev/null
    fi
    if [ "$SHELL" != "$FISH" ]; then
      /usr/bin/sudo /usr/bin/chsh -s "$FISH" "$USER"
    fi
  '';

  # mise's config file (.config/mise/config.toml) is only symlinked into place
  # during linkGeneration, so tool installs must run after that, not after
  # writeBoundary like a plain package would.
  home.activation.installMiseTools = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    export PATH="${pkgs.mise}/bin:$PATH"
    mise install
  '';

  home.activation.installAiCliTools = lib.hm.dag.entryAfter [ "installMiseTools" ] ''
    export PATH="$(${pkgs.mise}/bin/mise where node)/bin:$PATH"
    npm install -g --prefix "$HOME/.npm-global" \
      @anthropic-ai/claude-code \
      opencode-ai \
      @openai/codex \
      openclaw \
      t3 \
      @github/copilot
  '';

  # T3 Code: cada thread nuevo usa su propio worktree. Se combinan las claves
  # con jq porque T3 también escribe en settings.json.
  home.activation.configureT3Worktrees = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    T3_SETTINGS="$HOME/.t3/userdata/settings.json"
    mkdir -p "$(dirname "$T3_SETTINGS")"
    [ -s "$T3_SETTINGS" ] || echo '{}' > "$T3_SETTINGS"
    if ${pkgs.jq}/bin/jq --arg dir "$HOME/projects/working.trees" \
      '.worktreesDirectory = $dir | .defaultThreadEnvMode = "worktree"' \
      "$T3_SETTINGS" > "$T3_SETTINGS.tmp"; then
      mv "$T3_SETTINGS.tmp" "$T3_SETTINGS"
    else
      rm -f "$T3_SETTINGS.tmp"
      echo "warning: $T3_SETTINGS is not valid JSON; T3 worktree settings not applied" >&2
    fi
  '';

  # Google Antigravity CLI: instalador oficial (no está en nixpkgs todavía).
  # Se usa el binario "legacy" propio de Google en vez del paquete de nixpkgs
  # porque el login/credenciales de la cuenta Google están atados a ese build.
  home.activation.installAntigravityCli = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -x "$HOME/.local/bin/agy" ]; then
      ${pkgs.curl}/bin/curl -fsSL https://antigravity.google/cli/install.sh | \
        PATH="${pkgs.curl}/bin:${pkgs.wget}/bin:${pkgs.gnutar}/bin:${pkgs.gzip}/bin:${pkgs.gnugrep}/bin:${pkgs.coreutils}/bin:$PATH" \
        ${pkgs.bash}/bin/bash
    fi
  '';

  home.sessionPath = [ "$HOME/.npm-global/bin" "$HOME/.local/bin" ];

  # ---------------------------------------------------------------
  # SSH: keychain arranca un solo ssh-agent y lo comparte entre
  # terminales. Pide la passphrase en la primera terminal. No se usa el
  # servicio systemd porque WSLg puede montar encima de /run/user/<uid>
  # y ocultar su socket. Las llaves NO viven en este repo: cada máquina
  # genera las suyas en ~/.ssh.
  # ---------------------------------------------------------------
  programs.keychain = {
    enable = true;
    keys = [ "id_ed25519" ];
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings."*".AddKeysToAgent = "yes";
  };

  # ---------------------------------------------------------------
  # OpenClaw (WSL-native instance, isolated from the Windows install)
  # ---------------------------------------------------------------
  # - Runs against ~/.openclaw inside the WSL filesystem, own systemd
  #   --user service, own gateway token — not connected to the Windows
  #   Hub/companion app.
  # - The gateway token itself is NOT declared here: it's a secret and
  #   must not land in git. Generate one and put it in a gitignored
  #   ~/.openclaw/.env as OPENCLAW_GATEWAY_TOKEN=... (openclaw reads
  #   .env files under ~/.openclaw automatically).
  home.file.".config/openclaw/openclaw.template.json".source = ./openclaw.template.json;
  home.file.".local/bin/openclaw-sync-host-ip".source = ./openclaw-sync-host-ip.sh;
  home.file.".local/bin/openclaw-sync-host-ip".executable = true;

  # Persistent user services (the openclaw gateway's systemd --user unit)
  # need linger enabled so they survive after the interactive session ends.
  home.activation.enableLingerForOpenclaw = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ "$(/usr/bin/loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != "yes" ]; then
      /usr/bin/sudo /usr/bin/loginctl enable-linger "$USER" \
        || echo "warning: could not enable linger (needs an interactive sudo password); run 'sudo loginctl enable-linger $USER' yourself before installing the openclaw gateway daemon" >&2
    fi
  '';

  # First-apply bootstrap only: seed ~/.openclaw/openclaw.json from the
  # tracked template if it doesn't exist yet. Once openclaw has run
  # (onboarding, wizard, config writes), this file is openclaw-owned and
  # is deliberately left alone on subsequent switches.
  home.activation.bootstrapOpenclawConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    mkdir -p "$HOME/.openclaw"
    if [ ! -f "$HOME/.openclaw/openclaw.json" ]; then
      /usr/bin/install -m 600 "$HOME/.config/openclaw/openclaw.template.json" "$HOME/.openclaw/openclaw.json"
    fi
    "$HOME/.local/bin/openclaw-sync-host-ip" || true
  '';

  # ---------------------------------------------------------------
  # Git
  # ---------------------------------------------------------------
  programs.git = {
    enable = true;
    settings = {
      user = {
        name = "djanr2";
        email = "djanr2@gmail.com";
      };
      alias = {
        st = "status";
        co = "checkout";
        br = "branch";
        ci = "commit";
        df = "diff";
        lg = "log --oneline --graph --decorate";
        last = "log -1 HEAD";
        unstage = "restore --staged";
        amend = "commit --amend --no-edit";
      };
      init.defaultBranch = "main";
      merge.tool = "vscode";
      mergetool."vscode".cmd = "code --wait $MERGED";
      diff.tool = "vscode";
      difftool."vscode".cmd = "code --wait --diff $LOCAL $REMOTE";
    };
  };

  # ---------------------------------------------------------------
  # mise: versiones por defecto (ajustables por proyecto con .mise.toml)
  # ---------------------------------------------------------------
  home.file.".config/mise/config.toml".text = ''
    [tools]
    java = "temurin-21"
    node = "24"
    python = "3.13.7"

    [settings]
    experimental = true
  '';

  # ---------------------------------------------------------------
  # Zellij: layout base
  # ---------------------------------------------------------------
  home.file.".config/zellij/config.kdl".text = ''
    theme "default"
    default_shell "fish"
    pane_frames true
  '';

  # ---------------------------------------------------------------
  # Shell
  # ---------------------------------------------------------------
  programs.zsh = {
    enable = true;
    initContent = ''
      eval "$(${pkgs.mise}/bin/mise activate zsh)"
      openclaw-sync-host-ip 2>/dev/null &
    '';
    shellAliases = {
      ll = "ls -la";
      gs = "git status";
      proj = "cd ~/projects";
    };
  };

  programs.fish = {
    enable = true;
    shellInit = ''
      fish_add_path /nix/var/nix/profiles/default/bin
      fish_add_path $HOME/.nix-profile/bin
      fish_add_path $HOME/.npm-global/bin
      fish_add_path $HOME/.local/bin
      set -gx DISPLAY :0
      set -gx MOZ_ENABLE_WAYLAND 0
      mise activate fish | source
      openclaw-sync-host-ip 2>/dev/null &
    '';
    shellAliases = {
      ll = "ls -la";
      gs = "git status";
      proj = "cd ~/projects";
    };
  };

  # Atuin replaces Ctrl+R with a searchable, syncable command history
  programs.atuin = {
    enable = true;
  };

  programs.starship = {
    enable = true; # prompt, combina bien con la Nerd Font
    # >= 1.26.0 para mostrar info de Git en repos SHA-256 (25.05 trae 1.23.0)
    package = pkgs-unstable.starship;
  };
}
