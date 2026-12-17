{
  config,
  lib,
  ...
}:

let
  cfg = config.homeManager.applications.communication.discord;
in
{
  options.homeManager = {
    applications.communication.discord = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable Discord.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    programs.discord = {
      enable = true;
    };
  };
}
