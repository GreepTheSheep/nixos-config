{
  config,
  lib,
  pkgs,
  ...
}:

let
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
    };
  };

  config = lib.mkIf config.nixos.userEnvironment.game.steam.enable {
    programs.steam = {
      enable = true;
      package = lib.mkMerge [
        (lib.mkIf config.nixos.userEnvironment.game.vr.enable (
          pkgs.steam.override {
            extraProfile = ''
              # Fixes timezones on VRChat
              unset TZ
              # Allows Monado/WiVRn to be used
              export PRESSURE_VESSEL_IMPORT_OPENXR_1_RUNTIMES=1
            '';
          }
        ))
        (lib.mkIf (!config.nixos.userEnvironment.game.vr.enable) pkgs.steam)
      ];
      extraCompatPackages = with pkgs; [
        steam-play-none
      ];
      protontricks.enable = true;
      gamescopeSession.enable = true;
      remotePlay.openFirewall = true;
      dedicatedServer.openFirewall = true; # Open ports in the firewall for Source Dedicated Server
      extest.enable = true;
      localNetworkGameTransfers.openFirewall = true;
    };

    hardware.steam-hardware.enable = true;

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
