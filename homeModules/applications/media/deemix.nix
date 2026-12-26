{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.homeManager = {
    applications.media.deemix = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable Deemix CLI & WebUI.";
      };

      enableGUI = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Deemix GUI.";
      };
    };
  };

  config = {
    home.packages =
      with pkgs;
      lib.optionals config.homeManager.applications.media.deemix.enable [
        nur.repos.Greep.deemix
      ]
      ++ lib.optionals config.homeManager.applications.media.deemix.enable GUI [
        nur.repos.Greep.deemix-gui
      ];
  };
}
