_:

{
  homeManager = {
    applications = {
      enable = true;

      wallpaperengine.enable = false;
      sync.rclone.enable = false;
      development.enable = false;
      communication.enable = false;
      editing.enable = false;
      office.enable = false;
      media = {
        feishin.enable = false;
        jellyfin.enable = false;
        obs-studio.enable = false;
        pear-desktop.enable = false;
        qbittorrent.enable = false;
      };
    };

    base.tools.btop.enableGPUSupport = true;
  };
}
