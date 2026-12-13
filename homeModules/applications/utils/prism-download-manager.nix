{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.homeManager = {
    applications.utils.prism-download-manager = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable Prism Download Manager.";
      };
    };
  };

  config = lib.mkIf config.homeManager.applications.utils.prism-download-manager.enable {
    home.packages = with pkgs; [
      nur.repos.forkprince.prism
    ];
  };
}
