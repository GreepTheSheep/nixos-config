{ lib, ... }:

{
  homeManager = {
    applications = {
      enable = true;

      wallpaperengine.enable = false;
      sync.rclone.enable = false;
      development.enable = lib.mkForce false;
      communication.enable = lib.mkForce false;
      editing.enable = lib.mkForce false;
      office.enable = lib.mkForce false;

      utils.prism-download-manager.enable = lib.mkForce false;

      media = {
        feishin.enable = lib.mkForce false;
        jellyfin.enable = lib.mkForce false;
        obs-studio.enable = lib.mkForce false;
        pear-desktop.enable = lib.mkForce false;
        qbittorrent.enable = lib.mkForce false;
      };
    };

    base.tools.btop.enableGPUSupport = true;
  };
}
