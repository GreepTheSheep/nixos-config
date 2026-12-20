{ lib, ... }:

{
  homeManager = {
    applications = {
      enable = true;

      # Exceptions Deck : pas de fond d'écran animé ni de partage
      # clavier/souris (deskflow) sur une console portable.
      wallpaperengine.enable = false;
      sync.deskflow.enable = false;
      sync.rclone.enable = false;
    };

    # Hyprland est activé inconditionnellement par
    # homeModules/desktop/windowManager/default.nix : inutile sur le Deck.
    desktop.windowManager.enable = lib.mkForce false;

    base.tools.btop.enableGPUSupport = true;
  };
}
