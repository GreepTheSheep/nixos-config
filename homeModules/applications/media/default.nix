{ config, lib, ... }:

{
  imports = [
    ./audio.nix
    ./deemix.nix
    ./feishin.nix
    ./ffmpeg.nix
    ./jellyfin.nix
    ./mediaplayer.nix
    ./mixxx.nix
    ./mpv.nix
    ./obs-studio.nix
    ./pear-desktop.nix
    ./qbittorrent.nix
    ./yt-dlp.nix
  ];

  options.homeManager = {
    applications.media = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable media modules bundle.";
      };
    };
  };

  config = lib.mkIf config.homeManager.applications.media.enable {
    homeManager.applications.media = {
      audio.enable = true;
      deemix = {
        enable = lib.mkDefault false;
        enableGUI = lib.mkDefault false;
      };
      feishin.enable = true;
      ffmpeg.enable = true;
      jellyfin.enable = true;
      mediaplayer.enable = true;
      mixxx.enable = lib.mkDefault false;
      mpv.enable = true;
      obs-studio.enable = true;
      pear-desktop.enable = true;
      qbittorrent.enable = true;
      yt-dlp.enable = true;
    };
  };
}
