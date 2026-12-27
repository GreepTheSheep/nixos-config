{ config, lib, ... }:

{
  imports = [
    ./discord.nix
    ./element.nix
    ./mumble.nix
    ./thunderbird.nix
  ];

  options.homeManager = {
    applications.communication = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable communication modules bundle.";
      };
    };
  };

  config = lib.mkIf config.homeManager.applications.communication.enable {
    homeManager.applications.communication = {
      discord.enable = true;
      element.enable = lib.mkDefault false;
      mumble.enable = lib.mkDefault false;
      thunderbird.enable = true;
    };
  };
}
