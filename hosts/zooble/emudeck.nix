{ pkgs, ... }:

{
  # EmuDeck n'est pas packagé dans nixpkgs : il s'installe via son AppImage
  # (voir hosts/zooble/README.md) puis gère lui-même ses émulateurs en
  # flatpak --user et ses AppImages dans ~/Applications.
  #
  # Ici on fournit seulement les outils utilisés par ses scripts.
  environment.systemPackages = with pkgs; [
    zenity
    rsync
    newt # whiptail
    python3
    p7zip
  ];

  # EmuDeck ajoute lui-même le remote flathub en --user. Ce module active
  # flatpak + le remote flathub home-manager (Flatseal / Gearlever).
  nixos.userEnvironment.flatpak.enable = true;
}
