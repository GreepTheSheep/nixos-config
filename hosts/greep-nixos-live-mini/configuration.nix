{ lib, pkgs, ... }:

{
  options.host.nixpkgs = lib.mkOption {
    type = lib.types.enum [
      "stable"
      "unstable"
    ];
    default = "stable";
    description = "Nixpkgs channel to use for this host.";
  };

  config = {
    host.nixpkgs = "stable";

    networking.hostName = "greep-nixos-live-mini";

    # Utilisateur de l'ISO : autologin et sudo sans mot de passe via
    # profiles/installation-device.nix.
    users.users.greep = {
      isNormalUser = true;
      uid = 1000;
      extraGroups = [
        "wheel"
        "networkmanager"
        "video"
      ];
      initialHashedPassword = "";
      home = "/home/greep";
      createHome = true;
    };

    services.getty.autologinUser = lib.mkForce "greep";

    # Couleurs ANSI : agetty développe « \e » en ESC dans /etc/issue.
    # Liens en gris, ligne d'installation en cyan souligné, Network Manager
    # en rouge foncé ; chaque ligne est réinitialisée avec \e[0m.
    services.getty.helpLine = lib.mkForce ''
      NixOS live minimal by Greep - Used to install Greep's NixOS configuration
      \e[37mhttps://git.greep.fr/greep/nixos-config\e[0m
      \e[37mhttps://github.com/GreepTheSheep/nixos-config\e[0m

      \e[4;39mTo install:   \e[4;36mnixosinstall\e[0m

      Network Manager: \e[31mnmtui\e[0m
    '';

    # Script d'installation embarqué, copié dans ~greep au démarrage.
    environment.etc."nixos-install/full_install.sh" = {
      source = ../../full_install.sh;
      mode = "0755";
    };

    systemd.tmpfiles.rules = [
      "d /home/greep 0700 greep users -"
      "L+ /home/greep/full_install.sh - - - - /etc/nixos-install/full_install.sh"
    ];

    # Outils utilisés par le script (le profil installation-device fournit
    # déjà git, parted, cryptsetup, rsync, screen, nvme-cli, ...).
    environment.systemPackages = with pkgs; [
      btrfs-progs
      curl # récupération du full_install.sh à jour par nixosinstall
      dosfstools
      util-linux
      sbctl # Secure Boot : clés et signature du système installé
      sbsigntool # sbsign/sbverify pour les binaires EFI
      fastfetch # bonus

      # Commande nixosinstall : récupère le full_install.sh le plus récent
      # (git.greep.fr puis GitHub) et retombe sur la copie embarquée dans
      # l'ISO si aucune source n'est joignable. Puis lance le script avec
      # sudo si besoin.
      (writeShellScriptBin "nixosinstall" ''
        set -euo pipefail

        repo_gitea="https://git.greep.fr/greep/nixos-config"
        url_gitea="$repo_gitea/raw/branch/unstable/full_install.sh"
        url_github="https://raw.githubusercontent.com/GreepTheSheep/nixos-config/unstable/full_install.sh"
        bundled=${../../full_install.sh}

        # Un script valide est non vide, commence par un shebang et passe
        # l'analyse syntaxique de bash. Cela écarte les pages HTML de login,
        # les erreurs HTTP transformées en contenu, etc.
        is_valid() {
          [ -s "$1" ] || return 1
          [ "$(head -c 2 "$1")" = "#!" ] || return 1
          bash -n "$1" 2>/dev/null
        }

        try_curl() {
          local url="$1" out="$2"
          curl -fsSL --proto '=https' --tlsv1.2 \
            --connect-timeout 8 --max-time 60 --retry 1 \
            -o "$out" "$url" 2>/dev/null || return 1
          is_valid "$out"
        }

        # L'interface web de git.greep.fr exige une connexion (donc le raw
        # redirige vers /user/login), mais le protocole git est accessible
        # anonymement. Clone partiel : seuls le commit et le blob du script
        # sont téléchargés (~100 Ko).
        try_gitea_git() {
          local out="$1" dir
          dir="$(mktemp -d /tmp/nixosinstall-git.XXXXXX)"
          if ! GIT_TERMINAL_PROMPT=0 timeout 90 git clone -q --depth 1 \
                --branch unstable --filter=blob:none --no-checkout \
                "$repo_gitea" "$dir" >/dev/null 2>&1; then
            rm -rf "$dir"
            dir="$(mktemp -d /tmp/nixosinstall-git.XXXXXX)"
            if ! GIT_TERMINAL_PROMPT=0 timeout 180 git clone -q --depth 1 \
                  --branch unstable "$repo_gitea" "$dir" >/dev/null 2>&1; then
              rm -rf "$dir"
              return 1
            fi
          fi
          timeout 60 git -C "$dir" show HEAD:full_install.sh >"$out" 2>/dev/null \
            || {
              rm -rf "$dir"
              return 1
            }
          rm -rf "$dir"
          is_valid "$out"
        }

        script=""
        origin=""

        if [ "''${NIXOSINSTALL_LOCAL:-0}" = 1 ]; then
          script="$bundled"
          echo "nixosinstall : copie embarquée forcée (NIXOSINSTALL_LOCAL=1)"
        else
          tmp="$(mktemp /tmp/nixosinstall.XXXXXX)"
          if try_curl "$url_gitea" "$tmp"; then
            script="$tmp"
            origin="git.greep.fr"
          elif try_gitea_git "$tmp"; then
            script="$tmp"
            origin="git.greep.fr (git)"
          elif try_curl "$url_github" "$tmp"; then
            script="$tmp"
            origin="GitHub"
          fi

          if [ -z "$script" ]; then
            rm -f "$tmp"
            script="$bundled"
            echo "nixosinstall : récupération impossible, copie embarquée utilisée" >&2
          else
            echo "nixosinstall : script récupéré depuis $origin"
            echo "nixosinstall : sha256 $(sha256sum "$script" | cut -d' ' -f1)"
          fi
        fi

        if [ "$(id -u)" -ne 0 ]; then
          exec sudo bash "$script" "$@"
        fi
        exec bash "$script" "$@"
      '')
    ];

    # Installation pilotée par SSH possible.
    networking.firewall.allowedTCPPorts = [ 22 ];
    nix.settings.trusted-users = [ "greep" ];
  };
}
