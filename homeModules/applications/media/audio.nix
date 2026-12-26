{
  config,
  osConfig,
  lib,
  pkgs,
  ...
}:

{
  options.homeManager = {
    applications.media.audio = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable audio tools.";
      };
    };
  };

  config = lib.mkIf config.homeManager.applications.media.audio.enable {
    home.packages =
      with pkgs;
      [
        easyeffects
        crosspipe
      ]
      ++ lib.optionals osConfig.nixos.userEnvironment.io.bluetooth.enable [
        nur.repos.Greep.eara # Manage Nothing Ear(a) earbuds
      ];
  };
}
