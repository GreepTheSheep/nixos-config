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
        description = "Enable Deemix GUI.";
      };
    };
  };

  config = lib.mkIf config.homeManager.applications.media.deemix.enable {
    home.packages = with pkgs; [
      nur.repos.Greep.deemix-gui
    ];
  };
}
