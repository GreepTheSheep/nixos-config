{
  config,
  lib,
  pkgs,
  ...
}:

{
  # Compléments à programs.steam, appliqués au paquet Steam de Jovian.
  #
  # On n'active volontairement pas nixos.userEnvironment.game.steam : ce
  # module écraserait programs.steam.package (Jovian patche Steam pour le Deck
  # UI) et activerait une session gamescope en double.
  programs = {
    steam = {
      protontricks.enable = true;
      extraCompatPackages = [ pkgs.steam-play-none ];

      remotePlay.openFirewall = true;
      dedicatedServer.openFirewall = true;
      localNetworkGameTransfers.openFirewall = true;
    };

    gamemode.enable = true;
  };

  environment.defaultPackages = with pkgs; [
    umu-launcher
    sgdboop
  ];

  # GE-Proton visible par Steam et par les lanceurs non-Steam.
  systemd.user.tmpfiles.rules = [
    "L+ %h/.local/share/Steam/compatibilitytools.d/GE-Proton - - - - ${pkgs.proton-ge-bin.steamcompattool}"
  ];
}
