{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.nixos.userEnvironment.game.steam;

  # proton-ge-bin ne peut pas entrer dans un environnement : sa sortie `out`
  # n'est qu'un fichier texte et buildEnv refuse les fichiers. L'arborescence
  # du compat tool est dans la sortie `steamcompattool`.
  proton-ge = pkgs.proton-ge-bin;
in
{
  options.nixos = {
    userEnvironment.game.steam = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable steam.";
      };

      package = lib.mkOption {
        type = lib.types.nullOr lib.types.package;
        default = null;
        example = lib.literalExpression "pkgs.steam.override { extraEnv.MANGOHUD = true; }";
        description = ''
          Steam package to use.

          When null, this module does not define `programs.steam.package`: the
          nixpkgs default is used, or the package set by another module (for
          example `pkgs.jovianPackages.steam` on a Steam Deck).
        '';
      };

      desktopAutostart = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Start Steam in desktop mode, SteamOS' KDE preset.";
      };

      gamescopeSession = lib.mkOption {
        type = lib.types.bool;
        default = true;
        example = false;
        description = ''
          Enable the nixpkgs gamescope session.

          Disable it when another module provides its own gaming session, for
          example Jovian-NixOS on the Steam Deck.
        '';
      };

      extest = lib.mkOption {
        type = lib.types.bool;
        default = true;
        example = false;
        description = "Load extest to translate X11 input events into gamepad events.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    programs.steam = {
      enable = true;

      # package = null -> aucune définition, on laisse la priorité au paquet
      # par défaut de nixpkgs ou à celui d'un autre module (Jovian).
      package = lib.mkMerge [
        (lib.mkIf (cfg.package != null) cfg.package)
        (lib.mkIf (cfg.package == null && config.nixos.userEnvironment.game.vr.enable) (
          pkgs.steam.override {
            extraProfile = ''
              # Fixes timezones on VRChat
              unset TZ
              # Allows Monado/WiVRn to be used
              export PRESSURE_VESSEL_IMPORT_OPENXR_1_RUNTIMES=1
            '';
          }
        ))
      ];

      extraCompatPackages = with pkgs; [
        steam-play-none
      ];
      protontricks.enable = true;
      gamescopeSession.enable = cfg.gamescopeSession;
      remotePlay.openFirewall = true;
      dedicatedServer.openFirewall = true; # Open ports in the firewall for Source Dedicated Server
      extest.enable = cfg.extest;
      localNetworkGameTransfers.openFirewall = true;
    };

    environment.etc = lib.mkIf cfg.desktopAutostart {
      "xdg/autostart/steam.desktop".text = ''
        [Desktop Entry]
        Name=Steam
        Comment=Application for managing and playing games on Steam
        Exec=${config.programs.steam.package}/bin/steam -silent %U
        Icon=steam
        Terminal=false
        Type=Application
        Categories=Network;FileTransfer;Game;
        PrefersNonDefaultGPU=true
        X-KDE-RunOnDiscreteGpu=true
        OnlyShowIn=KDE;
      '';
    };

    hardware.steam-hardware.enable = true;

    programs.gamemode.enable = lib.mkDefault true;

    # Steam ne voit extraCompatPackages que via STEAM_EXTRA_COMPAT_TOOLS_PATHS,
    # donc rien n'existe sur le disque. Un lien dans compatibilitytools.d rend
    # GE-Proton visible aussi pour les lanceurs qui le cherchent sur le disque
    # (VODKA, jeux non-Steam) et pour Steam lui-meme.
    # Le nom du lien est volontairement stable : Steam affiche deja
    # `display_name = "GE-Proton"`, et un nom versionne laissait un ancien
    # lien (GE-Proton11-12) apres chaque mise a jour.
    systemd.user.tmpfiles.rules = [
      "L+ %h/.local/share/Steam/compatibilitytools.d/GE-Proton - - - - ${proton-ge.steamcompattool}"
    ];

    # Inclure SGDBoop, qui permet d'avoir l'intégration avec SteamGridDB
    environment.defaultPackages = with pkgs; [
      sgdboop
    ];
  };
}
